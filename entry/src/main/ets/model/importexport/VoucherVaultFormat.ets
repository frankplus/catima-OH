// Voucher Vault's export, as Catima's VoucherVaultImporter reads it: a JSON array of
// { description, expires, balanceMilliunits | balance, code, codeType, color } objects.
// Each becomes a new card in US dollars: store = description, card ID = code, expiry from
// 'yyyy-MM-ddTHH:mm:ss.SSS' (UTC), balance = balanceMilliunits / 1000 (or balance), barcode and colour mapped
// from Voucher Vault's names. An unknown codeType or color fails the import, as in Catima.
import { CardDb } from '../CardDb';
import { LoyaltyCard } from '../LoyaltyCard';
import { decodeUtf8 } from './CatimaFormat';
import { DEFAULT_ENCODING } from './CatimaCsv';
import { readLines } from './Csv';
import { formatError } from './ImportError';
import { ImportJournal } from './ImportJournal';
import { bigDecimalString, javaDoubleString, signedInt } from './JavaValues';

interface VoucherVaultCard {
  description?: string | number | boolean | null;
  expires?: string | number | null;
  balanceMilliunits?: number | string | null;
  balance?: number | string | null;
  code?: string | number | boolean | null;
  codeType?: string | number | null;
  color?: string | number | null;
}

/** org.json's getString on Android: a missing key throws, any other value is turned into text. */
function getString(v: string | number | boolean | null | undefined, key: string): string {
  if (v === undefined) {
    throw formatError(`No value for ${key}`);
  }
  return v === null ? 'null' : String(v);
}

function getNumber(v: number | string | null | undefined, key: string): number {
  const n = typeof v === 'number' ? v : (typeof v === 'string' && v.trim().length > 0 ? Number(v) : NaN);
  if (Number.isNaN(n)) {
    throw formatError(`Value at ${key} is not a number`);
  }
  return n;
}

/** SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS") in UTC, lenient, ignoring what follows. */
function parseExpiry(s: string): number {
  const m = /^(\d+)-(\d+)-(\d+)T(\d+):(\d+):(\d+)\.(\d+)/.exec(s);
  if (m === null) {
    throw formatError(`Unparseable date: "${s}"`);
  }
  return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]),
    Number(m[7]));
}

function barcodeType(codeType: string): string | null {
  switch (codeType) {
    case 'CODE128': return 'CODE_128';
    case 'CODE39': return 'CODE_39';
    case 'EAN13': return 'EAN_13';
    case 'PDF417': return 'PDF_417';
    case 'QR': return 'QR_CODE';
    case 'TEXT': return null;
    default: throw formatError(`Unknown barcode type found: ${codeType}`);
  }
}

/** android.graphics.Color of Voucher Vault's colour names, as signed ints. */
function headerColor(color: string): number {
  switch (color) {
    case 'GREY': return signedInt(0xFF888888);
    case 'BLUE': return signedInt(0xFF0000FF);
    case 'GREEN': return signedInt(0xFF00FF00);
    case 'ORANGE': return signedInt(0xFFFFA500);
    case 'PURPLE': return signedInt(0xFF800080);
    case 'RED': return signedInt(0xFFFF0000);
    case 'YELLOW': return signedInt(0xFFFFFF00);
    default: throw formatError(`Unknown colour type found: ${color}`);
  }
}

function toCard(j: VoucherVaultCard, nowSeconds: number): LoyaltyCard {
  const c = new LoyaltyCard();
  c.store = getString(j.description, 'description');
  if (j.expires !== undefined && j.expires !== null) {
    c.expiry = parseExpiry(getString(j.expires, 'expires'));
  }
  let balance = '0';
  if (j.balanceMilliunits !== undefined) {
    if (j.balanceMilliunits !== null) {
      balance = javaDoubleString(Math.trunc(getNumber(j.balanceMilliunits, 'balanceMilliunits')) / 1000.0);
    }
  } else if (j.balance !== undefined && j.balance !== null) {
    balance = javaDoubleString(getNumber(j.balance, 'balance'));
  }
  const canonical = bigDecimalString(balance);
  if (canonical === null) {
    throw formatError(`Character array is missing "exponent" mark 'e' or 'E': ${balance}`);
  }
  c.balance = canonical;
  c.balanceType = 'USD';
  c.cardId = getString(j.code, 'code');
  c.barcodeType = barcodeType(getString(j.codeType, 'codeType'));
  c.barcodeEncoding = DEFAULT_ENCODING;
  c.headerColor = headerColor(getString(j.color, 'color'));
  c.lastUsed = nowSeconds;
  return c;
}

/** The cards of a Voucher Vault export text; lastUsed is `nowSeconds`. */
export function parseVoucherVault(text: string, nowSeconds: number): LoyaltyCard[] {
  // Catima reads the file line by line and joins the lines without their line ends
  const joined = readLines(text).join('');
  let parsed: VoucherVaultCard[];
  try {
    parsed = JSON.parse(joined) as VoucherVaultCard[];
  } catch (e) {
    throw formatError(`Invalid JSON: ${(e as Error).message}`);
  }
  if (!Array.isArray(parsed)) {
    throw formatError('A JSONArray text must start with \'[\'');
  }
  const cards: LoyaltyCard[] = [];
  for (const j of parsed) {
    if (j === null || typeof j !== 'object' || Array.isArray(j)) {
      throw formatError('Value is not a JSONObject');
    }
    cards.push(toCard(j, nowSeconds));
  }
  return cards;
}

/** VoucherVaultImporter.importData on the bytes of the export. */
export async function importVoucherVault(db: CardDb, bytes: Uint8Array, journal: ImportJournal): Promise<void> {
  const cards = parseVoucherVault(decodeUtf8(bytes), Math.floor(Date.now() / 1000));
  for (const c of cards) {
    journal.cardInserted(await db.insertCard(c));
  }
}
