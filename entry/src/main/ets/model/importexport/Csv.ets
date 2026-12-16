// CSV as Apache Commons CSV 1.9 does it with CSVFormat.RFC4180, which Catima uses for its backups:
// quote '"' (doubled inside a quoted value), no escape character, CRLF record separator, empty lines kept as
// a record with one empty value, whitespace allowed after a closing quote.
//
// Printing follows the MINIMAL quote policy: a value is quoted when it is empty and first on its line, starts
// with a character up to '#', contains CR, LF, the quote or the delimiter, or ends with a character up to ' '.
// A null value is printed empty and never quoted.
import { formatError } from './ImportError';

/** One parsed record, read by the column names of its section's header, as CSVRecord. */
export class CsvRecord {
  values: string[];
  private header: Map<string, number>;

  constructor(values: string[], header: Map<string, number>) {
    this.values = values;
    this.header = header;
  }

  isMapped(key: string): boolean {
    return this.header.has(key);
  }

  /** The value of the column; throws ImportError 'format' when the record is shorter than the header. */
  get(key: string): string {
    const i = this.header.get(key);
    if (i === undefined) {
      throw formatError(`Mapping for ${key} not found`);
    }
    if (i >= this.values.length) {
      throw formatError(`Index for header '${key}' is ${i} but CSVRecord only has ${this.values.length} values`);
    }
    return this.values[i];
  }
}

function isWhitespace(c: string): boolean {
  return c === ' ' || c === '\t' || c === '\n' || c === '\r' || c === '\f' || c === '\u000B' ||
    (c >= '\u001C' && c <= '\u001F');
}

/** All records of the text; throws ImportError 'format' on a quote error, as the Commons CSV lexer does. */
export function parseCsv(text: string, delimiter: string): string[][] {
  const records: string[][] = [];
  let rec: string[] = [];
  const n = text.length;
  let i = 0;
  while (true) {
    if (i >= n) {
      // EOF at the start of a value: a value only when it follows a delimiter
      if (rec.length > 0) {
        rec.push('');
        records.push(rec);
      }
      return records;
    }
    let value = '';
    if (text[i] === '"') {
      i++;
      while (true) {
        if (i >= n) {
          throw formatError('EOF reached before encapsulated token finished');
        }
        if (text[i] === '"') {
          if (i + 1 < n && text[i + 1] === '"') {
            value += '"';
            i += 2;
          } else {
            i++;
            break;
          }
        } else {
          value += text[i];
          i++;
        }
      }
      while (i < n && text[i] !== delimiter && text[i] !== '\r' && text[i] !== '\n') {
        if (!isWhitespace(text[i])) {
          throw formatError('Invalid char between encapsulated token and delimiter');
        }
        i++;
      }
    } else {
      const start = i;
      while (i < n && text[i] !== delimiter && text[i] !== '\r' && text[i] !== '\n') {
        i++;
      }
      value = text.substring(start, i);
    }
    rec.push(value);
    if (i >= n) {
      records.push(rec);
      return records;
    }
    if (text[i] === delimiter) {
      i++;
      continue;
    }
    // end of line: CRLF, CR or LF
    if (text[i] === '\r' && i + 1 < n && text[i + 1] === '\n') {
      i++;
    }
    i++;
    records.push(rec);
    rec = [];
  }
}

/**
 * The records after the first, which names the columns (CSVFormat...setHeader()). An empty column name
 * throws ImportError 'format'; with a repeated name the last column wins.
 */
export function parseCsvWithHeader(text: string, delimiter: string): CsvRecord[] {
  const rows = parseCsv(text, delimiter);
  const out: CsvRecord[] = [];
  if (rows.length === 0) {
    return out;
  }
  const header = new Map<string, number>();
  const names = rows[0];
  for (let i = 0; i < names.length; i++) {
    if (names[i].trim().length === 0) {
      throw formatError(`A header name is missing in [${names.join(', ')}]`);
    }
    header.set(names[i], i);
  }
  for (let r = 1; r < rows.length; r++) {
    out.push(new CsvRecord(rows[r], header));
  }
  return out;
}

function needsQuotes(v: string, first: boolean, delimiter: string): boolean {
  if (v.length === 0) {
    return first;
  }
  if (v.charCodeAt(0) <= 0x23) { // '#'
    return true;
  }
  for (let i = 0; i < v.length; i++) {
    const c = v[i];
    if (c === '\n' || c === '\r' || c === '"' || c === delimiter) {
      return true;
    }
  }
  return v.charCodeAt(v.length - 1) <= 0x20;
}

/** One record as CSVPrinter.printRecord writes it, CRLF included. */
export function csvRecord(values: (string | null)[], delimiter: string = ','): string {
  let out = '';
  for (let i = 0; i < values.length; i++) {
    if (i > 0) {
      out += delimiter;
    }
    const v = values[i];
    if (v === null) {
      continue;
    }
    out += needsQuotes(v, i === 0, delimiter) ? '"' + v.replace(/"/g, '""') + '"' : v;
  }
  return out + '\r\n';
}

/** The lines of the text as BufferedReader.readLine gives them (terminators CRLF, CR or LF dropped). */
export function readLines(text: string): string[] {
  const lines: string[] = [];
  let start = 0;
  let i = 0;
  while (i < text.length) {
    const c = text[i];
    if (c === '\r' || c === '\n') {
      lines.push(text.substring(start, i));
      if (c === '\r' && i + 1 < text.length && text[i + 1] === '\n') {
        i++;
      }
      start = i + 1;
    }
    i++;
  }
  if (start < text.length) {
    lines.push(text.substring(start));
  }
  return lines;
}
