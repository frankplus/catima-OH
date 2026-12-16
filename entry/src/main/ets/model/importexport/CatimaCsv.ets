// catima.csv, the text part of a Catima backup, as CatimaExporter writes it (version 2) and CatimaImporter
// reads it (versions 1 and 2).
//
// Version 2: a line "2", an empty line, then three CSV sections separated by empty lines, each with its
// header: groups (_id), cards (_id, store, note, validfrom, expiry, balance, balancetype, cardid, barcodeid,
// barcodetype, barcodeencoding, headercolor, starstatus, lastused, archive) and card-group links
// (cardId, groupId). Version 1 (no version line): only the cards section.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LoyaltyCard } from '../LoyaltyCard';
import { CsvRecord, csvRecord, parseCsvWithHeader, readLines } from './Csv';
import { ImportError, formatError } from './ImportError';
import {
  bigDecimalString, canonicalCharset, isBarcodeFormatName, isCurrencyCode, parseJavaInt, parseJavaLong, signedInt
} from './JavaValues';

const TAG = 'CatimaCsv';

export const DEFAULT_ENCODING = 'ISO-8859-1';

const CARD_COLUMNS: string[] = ['_id', 'store', 'note', 'validfrom', 'expiry', 'balance', 'balancetype', 'cardid',
  'barcodeid', 'barcodetype', 'barcodeencoding', 'headercolor', 'starstatus', 'lastused', 'archive'];

export class CardGroupLink {
  cardId: number;
  groupId: string;

  constructor(cardId: number, groupId: string) {
    this.cardId = cardId;
    this.groupId = groupId;
  }
}

/** CatimaImporter.ImportedData. */
export class CatimaData {
  cards: LoyaltyCard[] = [];
  groups: string[] = [];
  cardGroups: CardGroupLink[] = [];
}

/** Catima's FormatException inside a section: in version 2 the section is retried with more lines. */
class SectionError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'SectionError';
  }
}

// Export

function cardRow(c: LoyaltyCard): (string | null)[] {
  const encoding = c.barcodeEncoding !== null && c.barcodeEncoding.length > 0 ?
    (canonicalCharset(c.barcodeEncoding) ?? c.barcodeEncoding) : DEFAULT_ENCODING;
  return [
    String(c.id), c.store, c.note,
    c.validFrom !== null ? String(c.validFrom) : '',
    c.expiry !== null ? String(c.expiry) : '',
    bigDecimalString(c.balance) ?? c.balance,
    c.balanceType,
    c.cardId,
    c.barcodeId,
    c.barcodeType ?? '',
    encoding,
    c.headerColor !== null ? String(signedInt(c.headerColor)) : null,
    String(c.starStatus), String(c.lastUsed), String(c.archiveStatus)
  ];
}

/** The catima.csv text of these groups (in order), cards (in order) and links, CRLF line ends. */
export function catimaCsv(groups: string[], cards: LoyaltyCard[], links: CardGroupLink[]): string {
  let out = csvRecord(['2']) + '\r\n' + csvRecord(['_id']);
  for (const g of groups) {
    out += csvRecord([g]);
  }
  out += '\r\n' + csvRecord(CARD_COLUMNS);
  for (const c of cards) {
    out += csvRecord(cardRow(c));
  }
  out += '\r\n' + csvRecord(['cardId', 'groupId']);
  for (const l of links) {
    out += csvRecord([String(l.cardId), l.groupId]);
  }
  return out;
}

// Import: CSVHelpers

function extractString(key: string, r: CsvRecord, def: string | null): string | null {
  return r.isMapped(key) ? r.get(key) : def;
}

function extractInt(key: string, r: CsvRecord): number {
  if (!r.isMapped(key)) {
    throw new SectionError(`Field not used but expected: ${key}`);
  }
  const v = r.get(key);
  if (v.length === 0) {
    throw new SectionError(`Field is empty: ${key}`);
  }
  const n = parseJavaInt(v);
  if (n === null) {
    throw new SectionError(`Failed to parse field: ${key}`);
  }
  return n;
}

/** extractInt/extractLong whose FormatException the importer ignores: null instead. */
function optionalNumber(key: string, r: CsvRecord, long: boolean): number | null {
  if (!r.isMapped(key)) {
    return null;
  }
  const v = r.get(key);
  return long ? parseJavaLong(v) : parseJavaInt(v);
}

function importLoyaltyCard(r: CsvRecord): LoyaltyCard {
  const c = new LoyaltyCard();
  c.id = extractInt('_id', r);
  c.store = extractString('store', r, '') ?? '';
  if (c.store.length === 0) {
    throw new SectionError('No store listed, but is required');
  }
  c.note = extractString('note', r, '') ?? '';
  c.validFrom = optionalNumber('validfrom', r, true);
  c.expiry = optionalNumber('expiry', r, true);
  c.balance = '0';
  const balance = extractString('balance', r, null);
  if (balance !== null) {
    c.balance = bigDecimalString(balance) ?? '0';
  }
  const balanceType = extractString('balancetype', r, '') ?? '';
  if (balanceType.length > 0) {
    if (!isCurrencyCode(balanceType)) {
      throw formatError(`Unknown currency ${balanceType}`);
    }
    c.balanceType = balanceType;
  }
  c.cardId = extractString('cardid', r, '') ?? '';
  if (c.cardId.length === 0) {
    throw new SectionError('No card ID listed, but is required');
  }
  const barcodeId = extractString('barcodeid', r, '') ?? '';
  c.barcodeId = barcodeId.length > 0 ? barcodeId : null;
  const barcodeType = extractString('barcodetype', r, '') ?? '';
  if (barcodeType.length > 0) {
    if (!isBarcodeFormatName(barcodeType)) {
      throw formatError(`No enum constant BarcodeFormat.${barcodeType}`);
    }
    c.barcodeType = barcodeType;
  }
  // Exports older than Catima 2.41.0 lack the encoding: ISO-8859-1, as database migration 19 forces
  c.barcodeEncoding = DEFAULT_ENCODING;
  const encoding = extractString('barcodeencoding', r, '') ?? '';
  if (encoding.length > 0) {
    const canonical = canonicalCharset(encoding);
    if (canonical === null) {
      throw formatError(`Unsupported charset ${encoding}`);
    }
    c.barcodeEncoding = canonical;
  }
  c.headerColor = optionalNumber('headercolor', r, false);
  const star = optionalNumber('starstatus', r, false);
  c.starStatus = star === 1 ? 1 : 0;
  const archive = optionalNumber('archive', r, false);
  c.archiveStatus = archive === 1 ? 1 : 0;
  c.lastUsed = optionalNumber('lastused', r, true) ?? 0;
  c.zoomLevel = 100;
  c.zoomLevelWidth = 100;
  return c;
}

function sectionRecords(data: string): CsvRecord[] {
  try {
    return parseCsvWithHeader(data, ',');
  } catch (e) {
    if (e instanceof ImportError) {
      throw new SectionError((e as ImportError).message);
    }
    throw e as Error;
  }
}

function parseGroups(data: string): string[] {
  return sectionRecords(data).map((r: CsvRecord): string => {
    const id = extractString('_id', r, null);
    if (id === null) {
      throw new SectionError('Group has no ID');
    }
    return id;
  });
}

function parseCards(data: string): LoyaltyCard[] {
  return sectionRecords(data).map((r: CsvRecord): LoyaltyCard => importLoyaltyCard(r));
}

function parseLinks(data: string): CardGroupLink[] {
  return sectionRecords(data).map((r: CsvRecord): CardGroupLink => {
    const cardId = extractInt('cardId', r);
    const groupId = extractString('groupId', r, null);
    if (groupId === null) {
      throw new SectionError('Group has no ID');
    }
    return new CardGroupLink(cardId, groupId);
  });
}

function isJavaWhitespace(c: string): boolean {
  return c === ' ' || c === '\t' || c === '\n' || c === '\r' || c === '\f' || c === '\u000B' ||
    (c >= '\u001C' && c <= '\u001F');
}

/** CatimaImporter.parseVersion: up to five digits followed by whitespace, else 1. */
export function parseVersion(text: string): number {
  let digits = '';
  for (let i = 0; ; i++) {
    if (i >= text.length) {
      return 1;
    }
    const c = text[i];
    if (isJavaWhitespace(c)) {
      break;
    }
    if (c < '0' || c > '9' || digits.length >= 5) {
      return 1;
    }
    digits += c;
  }
  return digits.length === 0 ? 1 : Number(digits);
}

function parseV2(text: string): CatimaData {
  const data = new CatimaData();
  const lines = readLines(text);
  let next = 0;
  let part = 0;
  let section = '';
  while (true) {
    const line: string | null = next < lines.length ? lines[next++] : null;
    if (line !== null && line.length > 0) {
      section += line + '\n';
      continue;
    }
    let parsed = false;
    try {
      switch (part) {
        case 0:
          break; // the version
        case 1:
          data.groups = parseGroups(section);
          break;
        case 2:
          data.cards = parseCards(section);
          break;
        case 3:
          data.cardGroups = parseLinks(section);
          break;
        default:
          throw formatError('Issue parsing CSV data, too many parts for v2 parsing');
      }
      parsed = true;
    } catch (e) {
      if (!(e instanceof SectionError)) {
        throw e as Error;
      }
      // a quoted value may span an empty line: read on and try the section again
      hilog.info(0x0001, TAG, 'section %{public}d incomplete: %{public}s', part, (e as Error).message);
    }
    if (line === null) {
      break;
    }
    if (parsed) {
      part += 1;
      section = '';
    } else {
      section += line + '\n';
    }
  }
  return data;
}

/** The data of a catima.csv text, version 1 or 2; throws ImportError 'format' as Catima fails. */
export function parseCatimaCsv(text: string): CatimaData {
  const version = parseVersion(text);
  try {
    if (version === 1) {
      const data = new CatimaData();
      data.cards = parseCards(text);
      return data;
    }
    if (version === 2) {
      return parseV2(text);
    }
  } catch (e) {
    if (e instanceof SectionError) {
      throw formatError(`Issue parsing CSV data: ${(e as Error).message}`);
    }
    throw e as Error;
  }
  throw formatError(`No code to parse version ${version}`);
}
