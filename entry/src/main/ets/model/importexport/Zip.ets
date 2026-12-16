// Reading and writing .zip archives in memory, enough for Catima backups and Fidme exports.
//
// writeZip: every entry deflated (zip4j's default), and with a password encrypted with WinZip AES-256
// (AE-2, as Catima's CatimaExporter makes zip4j write it).
// readZip: entries stored or deflated, plain, WinZip AES (AE-1/AE-2, any strength) or traditional
// PKWARE encryption; sizes come from the central directory, so data descriptors are handled. An encrypted
// entry without a password throws ImportError 'password', a wrong password 'badPassword'.
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { ImportError, formatError } from './ImportError';
import { AES_STRENGTH_256, aesDecrypt, aesEncrypt, passwordBytes } from './WinZipAes';

export class ZipEntry {
  name: string;
  data: Uint8Array;

  constructor(name: string, data: Uint8Array) {
    this.name = name;
    this.data = data;
  }
}

const SIG_LOCAL = 0x04034b50;
const SIG_CENTRAL = 0x02014b50;
const SIG_END = 0x06054b50;
const METHOD_STORED = 0;
const METHOD_DEFLATE = 8;
const METHOD_AES = 99;
const FLAG_ENCRYPTED = 0x1;
const FLAG_DESCRIPTOR = 0x8;
const FLAG_UTF8 = 0x800;
const AES_EXTRA_ID = 0x9901;

// CRC-32 (IEEE 802.3), as zip uses it.

const CRC_TABLE: Uint32Array = makeCrcTable();

function makeCrcTable(): Uint32Array {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
    }
    t[n] = c >>> 0;
  }
  return t;
}

function crcByte(crc: number, b: number): number {
  return (CRC_TABLE[(crc ^ b) & 0xff] ^ (crc >>> 8)) >>> 0;
}

export function crc32(data: Uint8Array): number {
  let c = 0xFFFFFFFF;
  for (let i = 0; i < data.length; i++) {
    c = CRC_TABLE[(c ^ data[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) >>> 0;
}

// Raw DEFLATE through zlib.

/** Raw DEFLATE (no zlib header): zlib's compress2 output without its 2-byte header and Adler-32 trailer. */
export async function deflateRaw(data: Uint8Array): Promise<Uint8Array> {
  if (data.length === 0) {
    return new Uint8Array([0x03, 0x00]); // the raw DEFLATE stream of nothing (zlib refuses an empty source)
  }
  const zip = zlib.createZipSync();
  const bound = data.length + (data.length >> 12) + (data.length >> 14) + (data.length >> 25) + 64;
  const dest = new ArrayBuffer(bound);
  const src = data.slice().buffer;
  const info = await zip.compress2(dest, src, zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION, data.length);
  if (info.status !== zlib.ReturnStatus.OK || info.destLen < 6) {
    throw new ImportError('io', `deflate failed: ${info.status}`);
  }
  return new Uint8Array(dest, 2, info.destLen - 6).slice();
}

/** Inflates raw DEFLATE data whose inflated size is expected to be `size`. */
export async function inflateRaw(data: Uint8Array, size: number): Promise<Uint8Array> {
  let cap = Math.max(size, 64);
  for (let attempt = 0; attempt < 8; attempt++) {
    const zip = zlib.createZipSync();
    const out = new ArrayBuffer(cap);
    const strm: zlib.ZStream = {
      nextIn: data.slice().buffer, availableIn: data.length, nextOut: out, availableOut: cap
    };
    await zip.inflateInit2(strm, -15);
    const status = await zip.inflate(strm, zlib.CompressFlushMode.FINISH);
    const after = await zip.getZStream();
    await zip.inflateEnd(strm);
    if (status === zlib.ReturnStatus.STREAM_END) {
      const n = after.totalOut ?? size;
      return new Uint8Array(out, 0, Math.min(n, cap)).slice();
    }
    if (status !== zlib.ReturnStatus.OK && status !== zlib.ReturnStatus.BUF_ERROR) {
      throw formatError(`inflate failed: ${status}`);
    }
    cap *= 4;
  }
  throw formatError('inflate: entry larger than announced');
}

// Little-endian byte building and reading.

class ByteSink {
  private chunks: Uint8Array[] = [];
  length: number = 0;

  bytes(b: Uint8Array): void {
    this.chunks.push(b);
    this.length += b.length;
  }

  u16(v: number): void {
    this.bytes(new Uint8Array([v & 0xff, (v >>> 8) & 0xff]));
  }

  u32(v: number): void {
    this.bytes(new Uint8Array([v & 0xff, (v >>> 8) & 0xff, (v >>> 16) & 0xff, (v >>> 24) & 0xff]));
  }

  toBytes(): Uint8Array {
    const out = new Uint8Array(this.length);
    let o = 0;
    for (const c of this.chunks) {
      out.set(c, o);
      o += c.length;
    }
    return out;
  }
}

function u16(b: Uint8Array, o: number): number {
  if (o + 2 > b.length) {
    throw formatError('Truncated zip file');
  }
  return b[o] | (b[o + 1] << 8);
}

function u32(b: Uint8Array, o: number): number {
  if (o + 4 > b.length) {
    throw formatError('Truncated zip file');
  }
  return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0;
}

// Writing.

class WrittenEntry {
  name: Uint8Array = new Uint8Array(0);
  flags: number = 0;
  method: number = 0;
  version: number = 20;
  crc: number = 0;
  compressedSize: number = 0;
  size: number = 0;
  extra: Uint8Array = new Uint8Array(0);
  offset: number = 0;
}

function aesExtra(actualMethod: number): Uint8Array {
  // id 0x9901, size 7, vendor version 2 (AE-2), vendor "AE", strength, actual compression method
  return new Uint8Array([0x01, 0x99, 7, 0, 2, 0, 0x41, 0x45, AES_STRENGTH_256, actualMethod & 0xff, 0]);
}

function dosTime(d: Date): number {
  return (d.getHours() << 11) | (d.getMinutes() << 5) | Math.floor(d.getSeconds() / 2);
}

function dosDate(d: Date): number {
  return ((Math.max(d.getFullYear(), 1980) - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
}

function writeHeaderCommon(sink: ByteSink, e: WrittenEntry, time: number, date: number): void {
  sink.u16(e.version);
  sink.u16(e.flags);
  sink.u16(e.method);
  sink.u16(time);
  sink.u16(date);
  sink.u32(e.crc);
  sink.u32(e.compressedSize);
  sink.u32(e.size);
  sink.u16(e.name.length);
  sink.u16(e.extra.length);
}

/** A zip archive of the entries, deflated, and encrypted with WinZip AES-256 when the password is not empty. */
export async function writeZip(entries: ZipEntry[], password: string): Promise<Uint8Array> {
  const sink = new ByteSink();
  const written: WrittenEntry[] = [];
  const now = new Date();
  const time = dosTime(now);
  const date = dosDate(now);
  const encoder = new util.TextEncoder();
  for (const entry of entries) {
    const e = new WrittenEntry();
    e.name = encoder.encodeInto(entry.name);
    e.size = entry.data.length;
    e.flags = FLAG_UTF8;
    let payload = await deflateRaw(entry.data);
    if (password.length > 0) {
      payload = aesEncrypt(password, payload, AES_STRENGTH_256);
      e.flags |= FLAG_ENCRYPTED;
      e.method = METHOD_AES;
      e.version = 51;
      e.crc = 0; // AE-2 stores no CRC
      e.extra = aesExtra(METHOD_DEFLATE);
    } else {
      e.method = METHOD_DEFLATE;
      e.crc = crc32(entry.data);
    }
    e.compressedSize = payload.length;
    e.offset = sink.length;
    sink.u32(SIG_LOCAL);
    writeHeaderCommon(sink, e, time, date);
    sink.bytes(e.name);
    sink.bytes(e.extra);
    sink.bytes(payload);
    written.push(e);
  }
  const cdStart = sink.length;
  for (const e of written) {
    sink.u32(SIG_CENTRAL);
    sink.u16((3 << 8) | e.version); // made by: Unix
    writeHeaderCommon(sink, e, time, date);
    sink.u16(0); // comment length
    sink.u16(0); // disk number
    sink.u16(0); // internal attributes
    sink.u32(0x81A40000); // external attributes: regular file, rw-r--r--
    sink.u32(e.offset);
    sink.bytes(e.name);
    sink.bytes(e.extra);
  }
  const cdSize = sink.length - cdStart;
  sink.u32(SIG_END);
  sink.u16(0);
  sink.u16(0);
  sink.u16(written.length);
  sink.u16(written.length);
  sink.u32(cdSize);
  sink.u32(cdStart);
  sink.u16(0);
  return sink.toBytes();
}

// Reading.

/** Whether the bytes start like a zip archive (a local file header or an empty archive's end record). */
export function isZip(b: Uint8Array): boolean {
  return b.length >= 4 && b[0] === 0x50 && b[1] === 0x4b &&
    ((b[2] === 3 && b[3] === 4) || (b[2] === 5 && b[3] === 6));
}

class CentralEntry {
  name: string = '';
  flags: number = 0;
  method: number = 0;
  modTime: number = 0;
  crc: number = 0;
  compressedSize: number = 0;
  size: number = 0;
  extra: Uint8Array = new Uint8Array(0);
  localOffset: number = 0;
}

function findEnd(b: Uint8Array): number {
  const min = Math.max(0, b.length - 22 - 65535);
  for (let o = b.length - 22; o >= min; o--) {
    if (b[o] === 0x50 && b[o + 1] === 0x4b && b[o + 2] === 5 && b[o + 3] === 6) {
      return o;
    }
  }
  throw formatError('Not a zip file');
}

function readCentral(b: Uint8Array): CentralEntry[] {
  const end = findEnd(b);
  const count = u16(b, end + 10);
  let o = u32(b, end + 16);
  const decoder = util.TextDecoder.create('utf-8');
  const out: CentralEntry[] = [];
  for (let i = 0; i < count; i++) {
    if (u32(b, o) !== SIG_CENTRAL) {
      throw formatError('Bad zip central directory');
    }
    const e = new CentralEntry();
    e.flags = u16(b, o + 8);
    e.method = u16(b, o + 10);
    e.modTime = u16(b, o + 12);
    e.crc = u32(b, o + 16);
    e.compressedSize = u32(b, o + 20);
    e.size = u32(b, o + 24);
    const nameLen = u16(b, o + 28);
    const extraLen = u16(b, o + 30);
    const commentLen = u16(b, o + 32);
    e.localOffset = u32(b, o + 42);
    if (e.compressedSize === 0xFFFFFFFF || e.size === 0xFFFFFFFF || e.localOffset === 0xFFFFFFFF) {
      throw formatError('Zip64 archives are not supported');
    }
    e.name = decoder.decodeToString(b.slice(o + 46, o + 46 + nameLen));
    e.extra = b.slice(o + 46 + nameLen, o + 46 + nameLen + extraLen);
    out.push(e);
    o += 46 + nameLen + extraLen + commentLen;
  }
  return out;
}

class AesInfo {
  version: number = 0;
  strength: number = 0;
  method: number = 0;
}

function aesInfo(extra: Uint8Array): AesInfo {
  let o = 0;
  while (o + 4 <= extra.length) {
    const id = u16(extra, o);
    const len = u16(extra, o + 2);
    if (id === AES_EXTRA_ID && len >= 7) {
      const info = new AesInfo();
      info.version = u16(extra, o + 4);
      info.strength = extra[o + 8];
      info.method = u16(extra, o + 9);
      return info;
    }
    o += 4 + len;
  }
  throw formatError('AES entry without its 0x9901 field');
}

/** Traditional PKWARE ("ZipCrypto") decryption; the 12-byte header's last byte checks the password. */
function zipCryptoDecrypt(password: string, payload: Uint8Array, check: number): Uint8Array {
  let k0 = 0x12345678;
  let k1 = 0x23456789;
  let k2 = 0x34567890;
  const update = (c: number): void => {
    k0 = crcByte(k0, c);
    k1 = (Math.imul((k1 + (k0 & 0xff)) >>> 0, 134775813) + 1) >>> 0;
    k2 = crcByte(k2, k1 >>> 24);
  };
  const pw = passwordBytes(password);
  for (let i = 0; i < pw.length; i++) {
    update(pw[i]);
  }
  if (payload.length < 12) {
    throw formatError('Encrypted entry too short');
  }
  const out = new Uint8Array(payload.length);
  for (let i = 0; i < payload.length; i++) {
    const t = (k2 | 2) & 0xffff;
    const c = payload[i] ^ ((Math.imul(t, t ^ 1) >>> 8) & 0xff);
    out[i] = c;
    update(c);
  }
  if (out[11] !== check) {
    throw new ImportError('badPassword', 'Wrong password');
  }
  return out.slice(12);
}

async function readEntry(b: Uint8Array, e: CentralEntry, password: string): Promise<Uint8Array> {
  if (u32(b, e.localOffset) !== SIG_LOCAL) {
    throw formatError('Bad zip local header');
  }
  const start = e.localOffset + 30 + u16(b, e.localOffset + 26) + u16(b, e.localOffset + 28);
  if (start + e.compressedSize > b.length) {
    throw formatError('Truncated zip entry');
  }
  let payload = b.slice(start, start + e.compressedSize);
  let method = e.method;
  let checkCrc = true;
  if ((e.flags & FLAG_ENCRYPTED) !== 0) {
    if (password.length === 0) {
      throw new ImportError('password', 'The file is encrypted');
    }
    if (method === METHOD_AES) {
      const info = aesInfo(e.extra);
      payload = aesDecrypt(password, payload, info.strength);
      method = info.method;
      checkCrc = info.version !== 2;
    } else {
      const check = (e.flags & FLAG_DESCRIPTOR) !== 0 ? (e.modTime >>> 8) & 0xff : e.crc >>> 24;
      payload = zipCryptoDecrypt(password, payload, check);
    }
  }
  let data: Uint8Array;
  if (method === METHOD_STORED) {
    data = payload;
  } else if (method === METHOD_DEFLATE) {
    data = e.size === 0 ? new Uint8Array(0) : await inflateRaw(payload, e.size);
  } else {
    throw formatError(`Unsupported zip compression method ${method}`);
  }
  if (checkCrc && crc32(data) !== e.crc) {
    throw formatError(`CRC mismatch in ${e.name}`);
  }
  return data;
}

/** Every entry of the archive, in central directory order, decrypted and inflated. */
export async function readZip(b: Uint8Array, password: string): Promise<ZipEntry[]> {
  const out: ZipEntry[] = [];
  for (const e of readCentral(b)) {
    out.push(new ZipEntry(e.name, await readEntry(b, e, password)));
  }
  return out;
}
