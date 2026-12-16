// WinZip AES encryption of one zip entry (AE-1/AE-2, compression method 99, extra field 0x9901), as zip4j
// writes it for Catima's password-protected exports.
//
// Key derivation: PBKDF2-HMAC-SHA1, 1000 iterations, over the UTF-8 password and the entry's salt, giving the
// AES key, then the HMAC key (same length), then a 2-byte password verifier.
// Payload: salt | verifier | AES-CTR ciphertext | first 10 bytes of HMAC-SHA1(ciphertext).
// WinZip's CTR mode counts little-endian from 1, so it is built here on AES-ECB (cryptoFramework's CTR
// mode counts big-endian).
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { ImportError } from './ImportError';

/** Strength code of the 0x9901 field: 1 = AES-128, 2 = AES-192, 3 = AES-256 (zip4j's default). */
export const AES_STRENGTH_256: number = 3;
const MAC_LENGTH = 10;
const ITERATIONS = 1000;

function keyLength(strength: number): number {
  if (strength < 1 || strength > 3) {
    throw new ImportError('format', `Unknown AES strength ${strength}`);
  }
  return 8 + 8 * strength;
}

function saltLength(strength: number): number {
  return 4 + 4 * strength;
}

class AesKeys {
  aesKey: Uint8Array = new Uint8Array(0);
  macKey: Uint8Array = new Uint8Array(0);
  verifier: Uint8Array = new Uint8Array(0);
}

export function passwordBytes(password: string): Uint8Array {
  return new util.TextEncoder().encodeInto(password);
}

function deriveKeys(password: Uint8Array, salt: Uint8Array, strength: number): AesKeys {
  const kl = keyLength(strength);
  const kdf = cryptoFramework.createKdf('PBKDF2|SHA1');
  const spec: cryptoFramework.PBKDF2Spec = {
    algName: 'PBKDF2', password: password, salt: salt, iterations: ITERATIONS, keySize: 2 * kl + 2
  };
  const out = kdf.generateSecretSync(spec).data;
  const keys = new AesKeys();
  keys.aesKey = out.slice(0, kl);
  keys.macKey = out.slice(kl, 2 * kl);
  keys.verifier = out.slice(2 * kl, 2 * kl + 2);
  return keys;
}

function sha1(parts: Uint8Array[]): Uint8Array {
  const md = cryptoFramework.createMd('SHA1');
  for (const p of parts) {
    if (p.length > 0) {
      md.updateSync({ data: p });
    }
  }
  return md.digestSync().data;
}

/** SHA-1 of the bytes as lowercase hex, as Catima's Utils.checksum. */
export function sha1Hex(data: Uint8Array): string {
  const d = sha1([data]);
  let s = '';
  for (let i = 0; i < d.length; i++) {
    s += (d[i] < 16 ? '0' : '') + d[i].toString(16);
  }
  return s;
}

/** HMAC-SHA1 (RFC 2104). */
export function hmacSha1(key: Uint8Array, data: Uint8Array): Uint8Array {
  const k = new Uint8Array(64);
  k.set(key.length > 64 ? sha1([key]) : key);
  const ipad = new Uint8Array(64);
  const opad = new Uint8Array(64);
  for (let i = 0; i < 64; i++) {
    ipad[i] = k[i] ^ 0x36;
    opad[i] = k[i] ^ 0x5c;
  }
  return sha1([opad, sha1([ipad, data])]);
}

/** AES-CTR with WinZip's little-endian counter starting at 1; encrypting and decrypting are the same. */
export function aesCtrLe(key: Uint8Array, data: Uint8Array): Uint8Array {
  const out = new Uint8Array(data.length);
  if (data.length === 0) {
    return out;
  }
  const blocks = Math.ceil(data.length / 16);
  const counters = new Uint8Array(blocks * 16);
  for (let b = 0; b < blocks; b++) {
    let n = b + 1;
    for (let i = 0; i < 8 && n > 0; i++) {
      counters[b * 16 + i] = n % 256;
      n = Math.floor(n / 256);
    }
  }
  const bits = key.length * 8;
  const symKey = cryptoFramework.createSymKeyGenerator(`AES${bits}`).convertKeySync({ data: key });
  const cipher = cryptoFramework.createCipher(`AES${bits}|ECB|NoPadding`);
  cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, null);
  const stream = cipher.doFinalSync({ data: counters }).data;
  for (let i = 0; i < data.length; i++) {
    out[i] = data[i] ^ stream[i];
  }
  return out;
}

function randomBytes(n: number): Uint8Array {
  return cryptoFramework.createRandom().generateRandomSync(n).data;
}

/** The encrypted payload of an entry whose (compressed) bytes are `plain`. */
export function aesEncrypt(password: string, plain: Uint8Array, strength: number): Uint8Array {
  const salt = randomBytes(saltLength(strength));
  const keys = deriveKeys(passwordBytes(password), salt, strength);
  const ct = aesCtrLe(keys.aesKey, plain);
  const mac = hmacSha1(keys.macKey, ct).slice(0, MAC_LENGTH);
  const out = new Uint8Array(salt.length + 2 + ct.length + MAC_LENGTH);
  out.set(salt, 0);
  out.set(keys.verifier, salt.length);
  out.set(ct, salt.length + 2);
  out.set(mac, salt.length + 2 + ct.length);
  return out;
}

/** The (compressed) bytes of an encrypted payload; a wrong password throws ImportError 'badPassword'. */
export function aesDecrypt(password: string, payload: Uint8Array, strength: number): Uint8Array {
  const sl = saltLength(strength);
  if (payload.length < sl + 2 + MAC_LENGTH) {
    throw new ImportError('format', 'AES entry too short');
  }
  const salt = payload.slice(0, sl);
  const keys = deriveKeys(passwordBytes(password), salt, strength);
  if (keys.verifier[0] !== payload[sl] || keys.verifier[1] !== payload[sl + 1]) {
    throw new ImportError('badPassword', 'Wrong password');
  }
  const ct = payload.slice(sl + 2, payload.length - MAC_LENGTH);
  const mac = hmacSha1(keys.macKey, ct);
  for (let i = 0; i < MAC_LENGTH; i++) {
    if (mac[i] !== payload[payload.length - MAC_LENGTH + i]) {
      throw new ImportError('format', 'AES authentication code mismatch');
    }
  }
  return aesCtrLe(keys.aesKey, ct);
}
