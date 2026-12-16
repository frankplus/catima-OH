// Cards as links, as Catima shares them (ImportURIHelper.java): https://catima.app/share#store=…&note=…&…, the
// fields in the fragment, each encoded as Java's URLEncoder does (space as '+'). Links of the two older hosts
// are read too, and fields given as query parameters.
import { LoyaltyCard } from './LoyaltyCard';
import { isSupportedFormat } from './CatimaBarcode';

const HOSTS: string[] = ['catima.app', 'thelastproject.github.io', 'brarcher.github.io'];
const PATHS: string[] = ['/share', '/Catima/share', '/loyalty-card-locker/share'];

/** Java's URLEncoder.encode(value, "UTF-8"): letters, digits and `.-*_` kept, space as '+', the rest %XX. */
export function javaUrlEncode(value: string): string {
  return encodeURIComponent(value)
    .replace(/[!'()~]/g, (c: string) => '%' + c.charCodeAt(0).toString(16).toUpperCase())
    .replace(/%20/g, '+');
}

/** Java's URLDecoder.decode(value, "UTF-8"): '+' is a space. */
export function javaUrlDecode(value: string): string {
  return decodeURIComponent(value.replace(/\+/g, ' '));
}

function append(parts: string[], key: string, value: string): void {
  parts.push(`${key}=${javaUrlEncode(value)}`);
}

/** The link that carries this card, field for field as Catima writes it. */
export function cardToUrl(c: LoyaltyCard): string {
  const parts: string[] = [];
  append(parts, 'store', c.store);
  append(parts, 'note', c.note);
  append(parts, 'balance', c.balance);
  if (c.balanceType !== null) {
    append(parts, 'balancetype', c.balanceType);
  }
  if (c.validFrom !== null) {
    append(parts, 'validfrom', String(c.validFrom));
  }
  if (c.expiry !== null) {
    append(parts, 'expiry', String(c.expiry));
  }
  append(parts, 'cardid', c.cardId);
  if (c.barcodeId !== null) {
    append(parts, 'barcodeid', c.barcodeId);
  }
  if (c.barcodeType !== null && c.barcodeType.length > 0) {
    append(parts, 'barcodetype', c.barcodeType);
  }
  append(parts, 'barcodeencoding', c.barcodeEncoding ?? 'ISO-8859-1');
  if (c.headerColor !== null) {
    append(parts, 'headercolor', String(c.headerColor));
  }
  return `https://${HOSTS[0]}${PATHS[0]}#${parts.join('&')}`;
}

/** The text a share sends: the greeting, then "Store: link" for each card. */
export function shareText(greeting: string, cards: LoyaltyCard[]): string {
  return `${greeting}\n\n${cards.map((c: LoyaltyCard) => `${c.store}: ${cardToUrl(c)}`).join('\n\n')}`;
}

/** Whether a link is one of Catima's share links (any of its three hosts). */
export function isShareUrl(url: string): boolean {
  const m = url.match(/^https?:\/\/([^/?#]+)([^?#]*)/i);
  if (m === null) {
    return false;
  }
  const path = m[2].replace(/\/$/, '');
  return HOSTS.some((h: string, i: number) => h === m[1].toLowerCase() && PATHS[i] === path);
}

function numberOrNull(v: string | undefined): number | null {
  if (v === undefined || v.length === 0) {
    return null;
  }
  const n = Number(v);
  if (!Number.isFinite(n)) {
    throw new Error(`not a number: ${v}`);
  }
  return n;
}

/**
 * The card a share link describes (not stored: id -1, as Catima opens it in the editor), or null when the link
 * is not a share link or lacks the store, note or card ID.
 */
export function parseShareUrl(url: string): LoyaltyCard | null {
  if (!isShareUrl(url)) {
    return null;
  }
  const kv: Map<string, string> = new Map();
  const hashAt = url.indexOf('#');
  const queryAt = url.indexOf('?');
  try {
    if (queryAt >= 0) {
      const query = url.substring(queryAt + 1, hashAt > queryAt ? hashAt : url.length);
      for (const part of query.split('&')) {
        const eq = part.indexOf('=');
        if (eq > 0) {
          kv.set(javaUrlDecode(part.substring(0, eq)), javaUrlDecode(part.substring(eq + 1)));
        }
      }
    }
    if (hashAt >= 0) {
      for (const part of url.substring(hashAt + 1).split('&')) {
        const eq = part.indexOf('=');
        if (eq > 0) {
          kv.set(part.substring(0, eq), javaUrlDecode(part.substring(eq + 1)));
        }
      }
    }
    const store = kv.get('store');
    const note = kv.get('note');
    const cardId = kv.get('cardid');
    if (store === undefined || note === undefined || cardId === undefined) {
      return null;
    }
    const c = new LoyaltyCard();
    c.id = -1;
    c.store = store;
    c.note = note;
    c.cardId = cardId;
    c.barcodeId = kv.get('barcodeid') ?? null;
    const type = kv.get('barcodetype') ?? '';
    c.barcodeType = type.length > 0 && isSupportedFormat(type) ? type : null;
    const enc = kv.get('barcodeencoding') ?? '';
    c.barcodeEncoding = enc.length > 0 ? enc : 'ISO-8859-1';
    const balance = kv.get('balance') ?? '';
    c.balance = balance.length > 0 ? String(numberOrNull(balance) ?? 0) : '0';
    const balanceType = kv.get('balancetype') ?? '';
    c.balanceType = balanceType.length > 0 ? balanceType : null;
    c.validFrom = numberOrNull(kv.get('validfrom'));
    c.expiry = numberOrNull(kv.get('expiry'));
    c.headerColor = numberOrNull(kv.get('headercolor'));
    c.lastUsed = Math.floor(Date.now() / 1000);
    return c;
  } catch (e) {
    return null;
  }
}
