// Apple Wallet passes as Catima reads them (PkpassParser.kt, PkpassesParser.kt): a .pkpass is a zip with
// pass.json, the logo (the largest of logo.png, logo@2x, logo@3x becomes the card's thumbnail) and translations
// in <locale>.lproj/pass.strings; a .pkpasses is a zip of .pkpass files. One result per pass and translation.
import { util } from '@kit.ArkTS';
import { LoyaltyCard } from './LoyaltyCard';
import { readZip, ZipEntry } from './importexport/Zip';

/** One card a pass file offers: the card, the label the chooser shows ('' for the only one), its logo (PNG). */
export class PassResult {
  card: LoyaltyCard;
  label: string;
  logo: Uint8Array | null;

  constructor(card: LoyaltyCard, label: string, logo: Uint8Array | null) {
    this.card = card;
    this.label = label;
    this.logo = logo;
  }
}

/** How the parser formats what it cannot leave raw (dates, money) and the texts it needs from resources. */
export interface PassFormatting {
  dateTime: (ms: number) => string;
  money: (value: string, currency: string) => string;
  noBarcode: string;
  cardWithNumber: (n: number) => string;
  cardWithNumberAndLocale: (n: number, locale: string) => string;
}

const BARCODE_FORMATS: Map<string, string> = new Map([
  ['PKBarcodeFormatQR', 'QR_CODE'], ['PKBarcodeFormatPDF417', 'PDF_417'], ['PKBarcodeFormatAztec', 'AZTEC'],
  ['PKBarcodeFormatCode128', 'CODE_128']
]);
const PASS_TYPES: string[] = ['boardingPass', 'coupon', 'eventTicket', 'generic'];
const FIELD_TYPES: string[] = ['headerFields', 'primaryFields', 'secondaryFields', 'auxiliaryFields', 'backFields'];

function text(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

/** pass.strings: "key" = "value"; lines, a value may run over several lines. */
function parseLanguageStrings(data: string): Map<string, string> {
  const out: Map<string, string> = new Map();
  let line = '';
  for (const l of data.split(/\r?\n/)) {
    line += l;
    if (!l.endsWith('\\";') && l.endsWith('";')) {
      const eq = line.indexOf('=');
      if (eq > 0) {
        const key = line.substring(0, eq).trim().replace(/^"/, '').replace(/"$/, '');
        const value = line.substring(eq + 1).trim().replace(/^"/, '').replace(/";$/, '').replace(/\\/g, '');
        out.set(key, value);
      }
      line = '';
    } else {
      line += '\n';
    }
  }
  return out;
}

/** "#RRGGBB", "#AARRGGBB" or "rgb(r, g, b)" as Java's signed ARGB int; null when it is none of them. */
export function parsePassColor(c: string): number | null {
  const s = c.trim();
  let argb = -1;
  const hex = s.match(/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/);
  if (hex !== null) {
    argb = parseInt(hex[1].length === 6 ? 'FF' + hex[1] : hex[1], 16);
  } else {
    const rgb = s.match(/^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$/);
    if (rgb === null) {
      return null;
    }
    const r = Number(rgb[1]);
    const g = Number(rgb[2]);
    const b = Number(rgb[3]);
    if (r > 255 || g > 255 || b > 255) {
      return null;
    }
    argb = 0xFF000000 + r * 65536 + g * 256 + b;
  }
  return argb | 0;
}

/** An ISO 8601 date-time with its zone (ZonedDateTime.parse), in ms; null when it is not one. */
function parseDateTime(v: string): number | null {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(v)) {
    return null;
  }
  const ms = Date.parse(v);
  return Number.isNaN(ms) ? null : ms;
}

class PassParser {
  private translations: Map<string, Map<string, string>> = new Map();
  private pass: Record<string, Object> | null = null;
  private logo: Uint8Array | null = null;
  private fmt: PassFormatting;

  constructor(entries: ZipEntry[], fmt: PassFormatting) {
    this.fmt = fmt;
    let logoSize = 0;
    for (const e of entries) {
      const parts = e.name.split('/');
      if (e.name.endsWith('/') || parts.length > 2) {
        continue;
      }
      if (parts.length === 2) {
        if (parts[0].endsWith('.lproj')) {
          this.translations.set(parts[0].replace(/\.lproj$/, ''), parseLanguageStrings(text(e.data)));
        }
        continue;
      }
      const size = e.name === 'logo.png' ? 1 : e.name === 'logo@2x.png' ? 2 : e.name === 'logo@3x.png' ? 3 : 0;
      if (size > logoSize) {
        this.logo = e.data;
        logoSize = size;
      } else if (e.name === 'pass.json') {
        this.pass = JSON.parse(text(e.data)) as Record<string, Object>;
      }
    }
    if (this.pass === null) {
      throw new Error('File lacks pass.json');
    }
  }

  locales(): string[] {
    return Array.from(this.translations.keys());
  }

  private tr(s: string, locale: string | null): string {
    return locale === null ? s : (this.translations.get(locale)?.get(s) ?? s);
  }

  private field(f: Record<string, Object>, locale: string | null): string {
    let value = this.tr(String(f['value']), locale);
    const when = parseDateTime(value);
    if (when !== null) {
      value = this.fmt.dateTime(when);
    }
    if (f['currencyCode'] !== undefined) {
      value = this.fmt.money(value, String(f['currencyCode']));
    } else if (f['numberStyle'] === 'PKNumberStylePercent') {
      value = `${value}%`;
    }
    const label = f['label'] !== undefined ? this.tr(String(f['label']), locale) : '';
    return label.length > 0 ? `${label}: ${value}` : value;
  }

  private fields(parent: Record<string, Object>, locale: string | null): string {
    const out: string[] = [];
    for (const t of FIELD_TYPES) {
      const arr = parent[t] as Record<string, Object>[] | undefined;
      if (!Array.isArray(arr)) {
        continue;
      }
      const lines = arr.map((f: Record<string, Object>) => this.field(f, locale));
      const content = lines.join('\n');
      if (content.length > 0) {
        out.push(content);
      }
    }
    return out.join('\n\n');
  }

  /** The barcode fields from one pass barcode, or false when its format is not one Catima reads. */
  private barcode(c: LoyaltyCard, b: Record<string, Object>): boolean {
    const type = BARCODE_FORMATS.get(String(b['format']));
    if (type === undefined) {
      return false;
    }
    c.barcodeType = type;
    if (b['altText'] !== undefined && b['message'] !== undefined) {
      c.cardId = String(b['altText']);
      c.barcodeId = String(b['message']);
    } else {
      c.cardId = String(b['message']);
      c.barcodeId = null;
    }
    if (b['messageEncoding'] !== undefined) {
      c.barcodeEncoding = String(b['messageEncoding']);
    }
    if (c.cardId === c.barcodeId) {
      c.barcodeId = null;
    }
    return true;
  }

  toCard(locale: string | null): LoyaltyCard {
    const p = this.pass as Record<string, Object>;
    if (Number(p['formatVersion']) !== 1) {
      throw new Error('unsupported formatVersion');
    }
    const c = new LoyaltyCard();
    c.id = -1;
    c.cardId = this.fmt.noBarcode;
    c.barcodeEncoding = 'ISO-8859-1';
    const logoText = p['logoText'] !== undefined ? String(p['logoText']) : '';
    c.store = logoText.length > 0 ? logoText : String(p['organizationName']);
    let note = this.tr(String(p['description']), locale);
    c.validFrom = p['relevantDate'] !== undefined ? parseDateTime(String(p['relevantDate'])) : null;
    c.expiry = p['expirationDate'] !== undefined ? parseDateTime(String(p['expirationDate'])) : null;
    c.headerColor = p['backgroundColor'] !== undefined ? parsePassColor(String(p['backgroundColor'])) : null;
    const barcodes: Record<string, Object>[] = [];
    if (Array.isArray(p['barcodes'])) {
      for (const b of p['barcodes'] as Record<string, Object>[]) {
        barcodes.push(b);
      }
    }
    if (p['barcode'] !== undefined) {
      barcodes.push(p['barcode'] as Record<string, Object>);
    }
    if (barcodes.length > 0 && !barcodes.some((b: Record<string, Object>) => this.barcode(c, b))) {
      throw new Error('no barcode Catima reads');
    }
    c.archiveStatus = p['voided'] === true ? 1 : 0;
    for (const t of PASS_TYPES) {
      if (p[t] !== undefined) {
        note += '\n\n' + this.fields(p[t] as Record<string, Object>, locale);
        break;
      }
    }
    c.note = note;
    c.lastUsed = 0;
    return c;
  }

  logoBytes(): Uint8Array | null {
    return this.logo;
  }
}

function resultsOfPass(entries: ZipEntry[], fmt: PassFormatting, number: number): PassResult[] {
  const parser = new PassParser(entries, fmt);
  const locales = parser.locales();
  if (locales.length === 0) {
    return [new PassResult(parser.toCard(null), number > 0 ? fmt.cardWithNumber(number) : '', parser.logoBytes())];
  }
  return locales.map((l: string) => new PassResult(parser.toCard(l),
    number > 0 ? fmt.cardWithNumberAndLocale(number, l) : l, parser.logoBytes()));
}

/** The cards in a .pkpass or .pkpasses file; throws when it is neither or holds no pass. */
export async function parsePassFile(bytes: Uint8Array, fmt: PassFormatting): Promise<PassResult[]> {
  const entries = await readZip(bytes, '');
  if (entries.some((e: ZipEntry) => e.name === 'pass.json')) {
    return resultsOfPass(entries, fmt, 0);
  }
  const out: PassResult[] = [];
  let n = 0;
  for (const e of entries) {
    if (e.name.endsWith('.pkpass')) {
      n++;
      const inner = resultsOfPass(await readZip(e.data, ''), fmt, n);
      for (const r of inner) {
        out.push(r);
      }
    }
  }
  if (out.length === 0) {
    throw new Error('no pass in the file');
  }
  return out;
}
