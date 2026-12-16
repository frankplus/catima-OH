import { describe, expect, it } from '@ohos/hypium';
import { util } from '@kit.ArkTS';
import { ImportError } from '../../../main/ets/model/importexport/ImportError';
import { aesCtrLe, hmacSha1, sha1Hex } from '../../../main/ets/model/importexport/WinZipAes';
import { ZipEntry, crc32, isZip, readZip, writeZip } from '../../../main/ets/model/importexport/Zip';

// Fixtures made on Linux from the same 86-byte catima.csv:
// AES_DEFLATE: 7z a -tzip -mem=AES256 -pPASS (WinZip AE-2, AES-256, deflate)
// AES_STORED:  7z a -tzip -mx=0 -mem=AES256 -pPASS (AE-2, stored)
// PLAIN:       zip -0 (stored.txt) then zip -9 (catima.csv)
// DESCRIPTOR:  Python zipfile writing to a stream (data descriptor, flag 0x8)
// ZIPCRYPTO:   zip -P PASS (traditional PKWARE encryption with a data descriptor)
const CSV_B64 = 'Y2F0aW1hLHRlc3QNCiJhICIicXVvdGVkIiIgdmFsdWUiLHNlY29uZCBsaW5lDQpjYXRpbWEsdGVzdA0KY2F0aW1hLHRlc3QNCmNh' +
  'dGltYSx0ZXN0DQo=';
const AES_DEFLATE = 'UEsDBDMAAQBjAJaSil0AAAAAVAAAAFYAAAAKAAsAY2F0aW1hLmNzdgGZBwACAEFFAwgALp8wwgBGQilF82m2Pxa5AoceyC3vP8T4' +
  's0PGhxEoWcN37sU1evItyb/datVE3RSdrdTvO0uPLz9Dk2vr4Ve7dmCdjii3GMNccW93jgoO+eKV2UkVUEsBAj8DMwABAGMAlpKKXQAAAABUAAAAVgAAAAoA' +
  'LwAAAAAAAAAggLSBAAAAAGNhdGltYS5jc3YKACAAAAAAAAEAGABNkmvJyojdAQAAAAAAAAAAAAAAAAAAAAABmQcAAgBBRQMIAFBLBQYAAAAAAQABAGcAAACH' +
  'AAAAAAA=';
const AES_STORED = 'UEsDBDMAAQBjAJaSil0AAAAAcgAAAFYAAAAKAAsAY2F0aW1hLmNzdgGZBwACAEFFAwAAlJTXD0i4NKjH+rARAZXQ8vFfhwY0pDjZ' +
  'n0UBzuCmCDtrHK0HyndjFgq2qoH2ClJxvk/hFwQHcTSka6sn7/14qlj1tj64TTTfYcmIAdpRXdfisy5jkjOlN/Ssgym8RJFSSHw0b5D4nfH+a11pYc9HQGrd' +
  'UEsBAj8DMwABAGMAlpKKXQAAAAByAAAAVgAAAAoALwAAAAAAAAAggLSBAAAAAGNhdGltYS5jc3YKACAAAAAAAAEAGABNkmvJyojdAQAAAAAAAAAAAAAAAAAA' +
  'AAABmQcAAgBBRQMAAFBLBQYAAAAAAQABAGcAAAClAAAAAAA=';
const PLAIN = 'UEsDBAoAAAAAALGTil2/f0VADQAAAA0AAAAKABwAc3RvcmVkLnR4dFVUCQADfeEaa33hGmt1eAsAAQToAwAABOgDAABzdG9yZWQg' +
  'ZW50cnkKUEsDBBQAAgAIAJaSil2eWvthNgAAAFYAAAAKABwAY2F0aW1hLmNzdlVUCQADa98aa2vfGmt1eAsAAQToAwAABOgDAABLTizJzE3UKUktLuHlUkpU' +
  'UFIqLM0vSU1RUlIoS8wpTVXSKU5Nzs9LUcjJzEvl5UpGVo6bAwBQSwECHgMKAAAAAACxk4pdv39FQA0AAAANAAAACgAYAAAAAAAAAAAAtIEAAAAAc3RvcmVk' +
  'LnR4dFVUBQADfeEaa3V4CwABBOgDAAAE6AMAAFBLAQIeAxQAAgAIAJaSil2eWvthNgAAAFYAAAAKABgAAAAAAAEAAAC0gVEAAABjYXRpbWEuY3N2VVQFAANr' +
  '3xprdXgLAAEE6AMAAAToAwAAUEsFBgAAAAACAAIAoAAAAMsAAAAAAA==';
const DESCRIPTOR = 'UEsDBBQACAAIANyTil0AAAAAAAAAAAAAAAAKAAAAY2F0aW1hLmNzdktOLMnMTdQpSS0u4eVSSlRQUioszS9JTVFSUihLzClN' +
  'VdIpTk3Oz0tRyMnMS+XlSkZWjpsDAFBLBwieWvthNgAAAFYAAABQSwECFAMUAAgACADck4pdnlr7YTYAAABWAAAACgAAAAAAAAAAAAAAgAEAAAAAY2F0aW1h' +
  'LmNzdlBLBQYAAAAAAQABADgAAABuAAAAAAA=';
const ZIPCRYPTO = 'UEsDBBQACQAIAJaSil2eWvthQgAAAFYAAAAKABwAY2F0aW1hLmNzdlVUCQADa98aa2vfGmt1eAsAAQToAwAABOgDAACcS0ZG0omp' +
  'N9kML4WMFGhl365Z585aK8AfEzmZjfdEoMGAQ4rYk7YVH2OF8qdBaEPEXv1n3Bn2h1xfX2qqihgGXf1QSwcInlr7YUIAAABWAAAAUEsBAh4DFAAJAAgAlpKK' +
  'XZ5a+2FCAAAAVgAAAAoAGAAAAAAAAQAAALSBAAAAAGNhdGltYS5jc3ZVVAUAA2vfGmt1eAsAAQToAwAABOgDAABQSwUGAAAAAAEAAQBQAAAAlgAAAAAA';

function b64(s: string): Uint8Array {
  return new util.Base64Helper().decodeSync(s);
}

function text(b: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(b);
}

function bytesOf(s: string): Uint8Array {
  return new util.TextEncoder().encodeInto(s);
}

function hex(b: Uint8Array): string {
  let s = '';
  for (let i = 0; i < b.length; i++) {
    s += (b[i] < 16 ? '0' : '') + b[i].toString(16);
  }
  return s;
}

async function errorKind(data: Uint8Array, password: string): Promise<string> {
  try {
    await readZip(data, password);
  } catch (e) {
    return e instanceof ImportError ? (e as ImportError).kind : 'other';
  }
  return 'none';
}

export default function zipTest() {
  describe('Zip', () => {
    it('crcAndHashKnownAnswers', 0, () => {
      expect(crc32(bytesOf('123456789'))).assertEqual(0xCBF43926);
      expect(crc32(new Uint8Array(0))).assertEqual(0);
      expect(sha1Hex(bytesOf('abc'))).assertEqual('a9993e364706816aba3e25717850c26c9cd0d89d');
      // RFC 2202 test case 2
      expect(hex(hmacSha1(bytesOf('Jefe'), bytesOf('what do ya want for nothing?'))))
        .assertEqual('effcdf6ae5eb2fa2d27416d5f184df9c259a7c79');
    })

    it('ctrIsItsOwnInverse', 0, () => {
      const key = new Uint8Array(32).fill(7);
      const data = bytesOf('a message longer than one AES block, and not a multiple of it');
      const enc = aesCtrLe(key, data);
      expect(hex(enc) === hex(data)).assertFalse();
      expect(text(aesCtrLe(key, enc))).assertEqual(text(data));
    })

    it('roundTripsDeflate', 0, async () => {
      const big = 'catima,'.repeat(2000);
      const zip = await writeZip([new ZipEntry('catima.csv', bytesOf(big)), new ZipEntry('empty.txt', new Uint8Array(0)),
        new ZipEntry('card_1_front.png', new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0, 1, 2, 255]))], '');
      expect(isZip(zip)).assertTrue();
      expect(zip.length < big.length / 4).assertTrue();
      const entries = await readZip(zip, '');
      expect(entries.length).assertEqual(3);
      expect(entries[0].name).assertEqual('catima.csv');
      expect(text(entries[0].data)).assertEqual(big);
      expect(entries[1].data.length).assertEqual(0);
      expect(hex(entries[2].data)).assertEqual('89504e47000102ff');
    })

    it('readsStoredDeflatedAndDescriptorEntries', 0, async () => {
      const csv = text(b64(CSV_B64));
      const plain = await readZip(b64(PLAIN), '');
      expect(plain.length).assertEqual(2);
      expect(plain[0].name).assertEqual('stored.txt');
      expect(text(plain[0].data)).assertEqual('stored entry\n');
      expect(text(plain[1].data)).assertEqual(csv);
      const dd = await readZip(b64(DESCRIPTOR), '');
      expect(text(dd[0].data)).assertEqual(csv);
    })

    it('roundTripsAes', 0, async () => {
      const zip = await writeZip([new ZipEntry('catima.csv', bytesOf('secret,data\r\n'))], 'pässword');
      const entries = await readZip(zip, 'pässword');
      expect(text(entries[0].data)).assertEqual('secret,data\r\n');
      expect(await errorKind(zip, 'wrong')).assertEqual('badPassword');
      expect(await errorKind(zip, '')).assertEqual('password');
    })

    it('reads7zWinZipAesKnownAnswer', 0, async () => {
      const csv = text(b64(CSV_B64));
      const deflated = await readZip(b64(AES_DEFLATE), 'PASS');
      expect(deflated[0].name).assertEqual('catima.csv');
      expect(text(deflated[0].data)).assertEqual(csv);
      const stored = await readZip(b64(AES_STORED), 'PASS');
      expect(text(stored[0].data)).assertEqual(csv);
      expect(await errorKind(b64(AES_DEFLATE), 'pass')).assertEqual('badPassword');
      expect(await errorKind(b64(AES_DEFLATE), '')).assertEqual('password');
    })

    it('readsZipCrypto', 0, async () => {
      const entries = await readZip(b64(ZIPCRYPTO), 'PASS');
      expect(text(entries[0].data)).assertEqual(text(b64(CSV_B64)));
      expect(await errorKind(b64(ZIPCRYPTO), 'nope')).assertEqual('badPassword');
    })

    it('rejectsNonZip', 0, async () => {
      expect(isZip(bytesOf('2\r\n\r\n_id'))).assertFalse();
      expect(await errorKind(bytesOf('not a zip at all, but long enough to scan'), '')).assertEqual('format');
    })
  })
}
