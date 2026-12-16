// How a card's values are shown: its header colour, the letter of its tile, dates and balances, as Catima
// computes them (LetterBitmap.kt, Utils.java).
import { common } from '@kit.AbilityKit';
import { LoyaltyCard } from '../model/LoyaltyCard';

/** Catima's letter tile palette (res/values/settings.xml, letter_tile_colors). */
const TILE_COLORS: number[] = [0xFFF16364, 0xFFF58559, 0xFFF9A43E, 0xFF67BF74, 0xFF59A2BE, 0xFF2093CD, 0xFFAD62A7];

/** Java's String.hashCode, so a name gets the colour it gets in the original. */
function javaHash(s: string): number {
  let h = 0;
  for (let i = 0; i < s.length; i++) {
    h = (Math.imul(31, h) + s.charCodeAt(i)) | 0;
  }
  return h;
}

export function defaultHeaderColor(store: string): number {
  return TILE_COLORS[Math.abs(javaHash(store)) % TILE_COLORS.length];
}

export function headerColorOf(card: LoyaltyCard): number {
  return card.headerColor !== null ? card.headerColor : defaultHeaderColor(card.store);
}

/** '#AARRGGBB' for an ARGB integer (a colour that belongs to the data). */
export function colorString(argb: number): string {
  const v = (argb >>> 0).toString(16).toUpperCase();
  return '#' + '00000000'.substring(v.length) + v;
}

/** Whether text on this background must be dark (relative luminance above one half, as Android's helper). */
export function needsDarkForeground(argb: number): boolean {
  const lin = (c: number): number => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  };
  const r = (argb >>> 16) & 0xFF;
  const g = (argb >>> 8) & 0xFF;
  const b = argb & 0xFF;
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b) > 0.5;
}

/** Black or white text, whichever reads on the header colour. */
export function foregroundColorOf(argb: number): Resource {
  return needsDarkForeground(argb) ? $r('app.color.card_text_dark') : $r('app.color.card_text_light');
}

/** The letter (or the first glyph) of a card's tile. */
export function tileLetter(store: string): string {
  const first = Array.from(store.trim())[0] ?? '';
  return first.toLocaleUpperCase();
}

function startOfToday(): number {
  const d = new Date();
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

export function hasExpired(expiry: number): boolean {
  return expiry < startOfToday();
}

export function isNotYetValid(validFrom: number): boolean {
  return validFrom > startOfToday();
}

/** A date in the user's locale, long form, as Android's DateFormat.LONG. */
export function formatDate(ms: number): string {
  return new Intl.DateTimeFormat(undefined, { dateStyle: 'long' }).format(new Date(ms));
}

/** The fraction digits of a currency (2 unless the locale data says otherwise). */
export function currencyDigits(code: string): number {
  try {
    const f = new Intl.NumberFormat('en', { style: 'currency', currency: code });
    return f.resolvedOptions().maximumFractionDigits ?? 2;
  } catch (e) {
    return 2;
  }
}

/** The balance with its currency, or "N points" when it has none. */
export function formatBalance(ctx: common.Context, balance: string, currency: string | null): string {
  const n = Number(balance);
  const value = Number.isNaN(n) ? 0 : n;
  if (currency === null || currency.length === 0) {
    const shown = Math.trunc(value).toString();
    return ctx.resourceManager.getIntPluralStringByNameSync('balancePoints', Math.trunc(value), shown);
  }
  try {
    const digits = currencyDigits(currency);
    return new Intl.NumberFormat(undefined, {
      style: 'currency', currency: currency, useGrouping: false,
      minimumFractionDigits: digits, maximumFractionDigits: digits
    }).format(value);
  } catch (e) {
    return `${value} ${currency}`;
  }
}

/** The balance as typed in the editor: no currency symbol, the currency's digits. */
export function formatBalanceValue(balance: string, currency: string | null): string {
  const n = Number(balance);
  const value = Number.isNaN(n) ? 0 : n;
  if (currency === null || currency.length === 0) {
    return Math.trunc(value).toString();
  }
  return value.toFixed(currencyDigits(currency));
}

/** A typed balance as stored ('.' as the decimal separator), or null when it is not a number. */
export function parseBalance(text: string, currency: string | null): string | null {
  const t = text.trim().replace(',', '.');
  if (t.length === 0) {
    return '0';
  }
  if (!/^-?\d*(\.\d*)?$/.test(t)) {
    return null;
  }
  const n = Number(t);
  if (Number.isNaN(n)) {
    return null;
  }
  if (currency === null || currency.length === 0) {
    return Math.trunc(n).toString();
  }
  return n.toFixed(currencyDigits(currency));
}

export function hostContext(ui: UIContext): common.UIAbilityContext {
  return ui.getHostContext() as common.UIAbilityContext;
}
