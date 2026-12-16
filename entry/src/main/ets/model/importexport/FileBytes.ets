// Whole-file reads and writes on an open file descriptor.
import { fileIo as fs } from '@kit.CoreFileKit';

const CHUNK = 64 * 1024;

/** Every byte of the file, read from its start. */
export function readAllFd(fd: number): Uint8Array {
  const chunks: Uint8Array[] = [];
  let total = 0;
  while (true) {
    const buf = new ArrayBuffer(CHUNK);
    const n = fs.readSync(fd, buf, { offset: total, length: CHUNK });
    if (n <= 0) {
      break;
    }
    chunks.push(new Uint8Array(buf, 0, n));
    total += n;
  }
  const out = new Uint8Array(total);
  let o = 0;
  for (const c of chunks) {
    out.set(c, o);
    o += c.length;
  }
  return out;
}

/** Writes the bytes from the start of the file. */
export function writeAllFd(fd: number, bytes: Uint8Array): void {
  let written = 0;
  while (written < bytes.length) {
    const part = bytes.slice(written, Math.min(bytes.length, written + CHUNK));
    const n = fs.writeSync(fd, part.buffer, { offset: written, length: part.length });
    if (n <= 0) {
      throw new Error('write returned no progress');
    }
    written += n;
  }
}
