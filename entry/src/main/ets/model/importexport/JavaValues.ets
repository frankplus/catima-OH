// The Java value parsing Catima's importers rely on, so a backup field reads here as it reads there:
// Integer.parseInt / Long.parseLong, new BigDecimal(s).toString(), Currency.getInstance, Charset.forName and
// zxing's BarcodeFormat.valueOf.

import { formatError } from './ImportError';

const INT_MIN = -2147483648;
const INT_MAX = 2147483647;

/** Integer.parseInt; null when Java throws NumberFormatException. */
export function parseJavaInt(s: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(s)) {
    return null;
  }
  const v = Number(s);
  return v >= INT_MIN && v <= INT_MAX ? v : null;
}

/** Long.parseLong; null when Java throws (values past 2^53 lose precision, as dates never reach them). */
export function parseJavaLong(s: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(s)) {
    return null;
  }
  const v = Number(s);
  return Math.abs(v) <= 9223372036854775807 ? v : null;
}

/** An ARGB colour as Java's signed int, as Catima stores and exports it. */
export function signedInt(v: number): number {
  return v | 0;
}

/** new BigDecimal(s).toString(); null when the text is not a BigDecimal. */
export function bigDecimalString(s: string): string | null {
  const m = /^([+-]?)([0-9]*)(?:\.([0-9]*))?(?:[eE]([+-]?[0-9]+))?$/.exec(s);
  if (m === null) {
    return null;
  }
  const intPart = m[2] ?? '';
  const frac = m[3] ?? '';
  if (intPart.length + frac.length === 0) {
    return null;
  }
  const exp = m[4] !== undefined ? Number(m[4]) : 0;
  if (!Number.isFinite(exp) || Math.abs(exp) > INT_MAX) {
    return null;
  }
  let coeff = (intPart + frac).replace(/^0+/, '');
  if (coeff.length === 0) {
    coeff = '0';
  }
  const negative = m[1] === '-' && coeff !== '0';
  const scale = frac.length - exp;
  const adjusted = -scale + (coeff.length - 1);
  let out: string;
  if (scale === 0) {
    out = coeff;
  } else if (scale > 0 && adjusted >= -6) {
    if (coeff.length > scale) {
      out = coeff.substring(0, coeff.length - scale) + '.' + coeff.substring(coeff.length - scale);
    } else {
      out = '0.' + '0'.repeat(scale - coeff.length) + coeff;
    }
  } else {
    out = coeff[0] + (coeff.length > 1 ? '.' + coeff.substring(1) : '') + 'E' +
      (adjusted > 0 ? '+' : '') + adjusted;
  }
  return (negative ? '-' : '') + out;
}

/** The ISO 4217 codes java.util.Currency knows (current and withdrawn). */
const CURRENCIES: string =
  'ADP AED AFA AFN ALL AMD ANG AOA ARS ATS AUD AWG AYM AZM AZN BAM BBD BDT BEF BGL BGN BHD BIF BMD BND BOB ' +
  'BOV BRL BSD BTN BWP BYB BYN BYR BZD CAD CDF CHE CHF CHW CLF CLP CNY COP COU CRC CSD CUC CUP CVE CYP CZK ' +
  'DEM DJF DKK DOP DZD EEK EGP ERN ESP ETB EUR FIM FJD FKP FRF GBP GEL GHC GHS GIP GMD GNF GRD GTQ GWP GYD ' +
  'HKD HNL HRK HTG HUF IDR IEP ILS INR IQD IRR ISK ITL JMD JOD JPY KES KGS KHR KMF KPW KRW KWD KYD KZT LAK ' +
  'LBP LKR LRD LSL LTL LUF LVL LYD MAD MDL MGA MGF MKD MMK MNT MOP MRO MRU MTL MUR MVR MWK MXN MXV MYR MZM ' +
  'MZN NAD NGN NIO NLG NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PTE PYG QAR ROL RON RSD RUB RUR RWF SAR SBD ' +
  'SCR SDD SDG SEK SGD SHP SIT SKK SLE SLL SOS SRD SRG SSP STD STN SVC SYP SZL THB TJS TMM TMT TND TOP TPE ' +
  'TRL TRY TTD TWD TZS UAH UGX USD USN USS UYI UYU UZS VEB VED VEF VES VND VUV WST XAF XAG XAU XBA XBB XBC ' +
  'XBD XCD XCG XDR XFO XFU XOF XPD XPF XPT XSU XTS XUA YER YUM ZAR ZMK ZMW ZWD ZWG ZWL ZWN ZWR';
const CURRENCY_SET: Set<string> = new Set<string>(CURRENCIES.split(' '));

/** Whether Currency.getInstance(code) succeeds. */
export function isCurrencyCode(code: string): boolean {
  return CURRENCY_SET.has(code);
}

/**
 * Charset.forName(name).name() for the Unicode, ASCII and Latin-1 names; null for any other name (Catima only
 * offers ISO-8859-1 and UTF-8).
 */
export function canonicalCharset(name: string): string | null {
  const n = name.toUpperCase().replace(/_/g, '-');
  if (n === 'UTF-8' || n === 'UTF8' || n === 'UNICODE-1-1-UTF-8') {
    return 'UTF-8';
  }
  if (n === 'ISO-8859-1' || n === 'ISO8859-1' || n === '8859-1' || n === 'LATIN1' || n === 'L1' ||
    n === 'ISO-LATIN-1' || n === 'IBM819' || n === 'CP819' || n === 'CSISOLATIN1' || n === '819' ||
    n === 'ISO-IR-100' || n === 'IBM-819' || n === 'ISO-8859-1:1987') {
    return 'ISO-8859-1';
  }
  if (n === 'US-ASCII' || n === 'ASCII' || n === 'ISO646-US' || n === 'DEFAULT' || n === 'CP367') {
    return 'US-ASCII';
  }
  if (n === 'UTF-16' || n === 'UTF16' || n === 'UTF-16BE' || n === 'UTF-16LE' || n === 'UTF-32') {
    return n === 'UTF16' ? 'UTF-16' : n;
  }
  return null;
}

/** zxing's BarcodeFormat names (CatimaBarcode.fromName accepts any of them). */
const ZXING_FORMATS: string[] = [
  'AZTEC', 'CODABAR', 'CODE_39', 'CODE_93', 'CODE_128', 'DATA_MATRIX', 'EAN_8', 'EAN_13', 'ITF', 'MAXICODE',
  'PDF_417', 'QR_CODE', 'RSS_14', 'RSS_EXPANDED', 'UPC_A', 'UPC_E', 'UPC_EAN_EXTENSION'
];

export function isBarcodeFormatName(name: string): boolean {
  return ZXING_FORMATS.includes(name);
}

/** String.trim: strips the characters up to ' ' from both ends. */
export function javaTrim(s: string): string {
  let a = 0;
  let b = s.length;
  while (a < b && s.charCodeAt(a) <= 0x20) {
    a++;
  }
  while (b > a && s.charCodeAt(b - 1) <= 0x20) {
    b--;
  }
  return s.substring(a, b);
}

/** String.valueOf(double) of a finite number: '10.0', '0.5', '1.0E7', '1.0E-4'. */
export function javaDoubleString(d: number): string {
  if (!Number.isFinite(d)) {
    throw formatError('Not a finite number');
  }
  const abs = Math.abs(d);
  if (abs === 0 || (abs >= 1e-3 && abs < 1e7)) {
    const s = String(d);
    return s.includes('.') ? s : s + '.0';
  }
  const parts = d.toExponential().split('e');
  const mantissa = parts[0].includes('.') ? parts[0] : parts[0] + '.0';
  return mantissa + 'E' + String(Number(parts[1]));
}
