// Catima's own backup format (CatimaExporter / CatimaImporter): a .zip holding catima.csv and the card
// pictures named card_<id>_<front|back|icon>.png, AES-256 encrypted when a password is given; a bare .csv
// is read too.
//
// Import, as CatimaImporter.saveAndDeduplicate:
// - a card whose id is free is inserted with that id;
// - a card whose id is taken by a card that differs (any field but lastUsed and zoom, or any picture) is
//   inserted with a new id, and its links and pictures follow it to that id;
// - a card identical to the one with its id (fields and picture bytes) is skipped;
// - groups are added unless they exist; links are added to the card's current groups.
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { CardDb, CardQuery } from '../CardDb';
import { Group, LoyaltyCard } from '../LoyaltyCard';
import {
  CARD_IMAGE_FILENAME_REGEX, IMAGE_LOCATION_TYPES, cardImageFileName, readCardImage, readImageFile,
  writeImageFile
} from '../CardImages';
import { CardGroupLink, CatimaData, DEFAULT_ENCODING, catimaCsv, parseCatimaCsv } from './CatimaCsv';
import { formatError } from './ImportError';
import { ImportJournal } from './ImportJournal';
import { bigDecimalString, canonicalCharset, signedInt } from './JavaValues';
import { sha1Hex } from './WinZipAes';
import { ZipEntry, isZip, readZip, writeZip } from './Zip';

// Export

/** The catima.csv text of the whole database. */
export async function exportCatimaCsv(db: CardDb): Promise<string> {
  const groups = (await db.getGroups()).map((g: Group) => g.name);
  const cards = await db.getCards(new CardQuery());
  const links: CardGroupLink[] = [];
  for (const c of cards) {
    for (const g of await db.getCardGroups(c.id)) {
      if (groups.includes(g)) {
        links.push(new CardGroupLink(c.id, g));
      }
    }
  }
  return catimaCsv(groups, cards, links);
}

/** The backup zip: catima.csv, then each card's pictures (front, back, icon); encrypted if password. */
export async function exportCatima(ctx: common.Context, db: CardDb, password: string): Promise<Uint8Array> {
  const entries: ZipEntry[] = [];
  const csv = await exportCatimaCsv(db);
  entries.push(new ZipEntry('catima.csv', new util.TextEncoder().encodeInto(csv)));
  for (const c of await db.getCards(new CardQuery())) {
    for (const t of IMAGE_LOCATION_TYPES) {
      const bytes = readCardImage(ctx, c.id, t);
      if (bytes !== null) {
        entries.push(new ZipEntry(cardImageFileName(c.id, t), bytes));
      }
    }
  }
  return writeZip(entries, password);
}

// Import

/** Uri.getLastPathSegment of a zip entry name. */
function lastPathSegment(name: string): string {
  const parts = name.split('/').filter((p: string) => p.length > 0);
  return parts.length > 0 ? parts[parts.length - 1] : '';
}

export function decodeUtf8(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

function encodingOf(e: string | null): string {
  return e === null || e.length === 0 ? DEFAULT_ENCODING : (canonicalCharset(e) ?? e);
}

function sameNumber(a: number | null, b: number | null): boolean {
  return a === null ? b === null : (b !== null && a === b);
}

/** LoyaltyCard.isDuplicate without lastUsed and zoom; pictures are compared by CatimaImporter.isDuplicate. */
function sameCard(a: LoyaltyCard, b: LoyaltyCard): boolean {
  return a.id === b.id && a.store === b.store && a.note === b.note && sameNumber(a.validFrom, b.validFrom) &&
    sameNumber(a.expiry, b.expiry) && (bigDecimalString(a.balance) ?? a.balance) === b.balance &&
    a.balanceType === b.balanceType && a.cardId === b.cardId && a.barcodeId === b.barcodeId &&
    a.barcodeType === b.barcodeType && encodingOf(a.barcodeEncoding) === encodingOf(b.barcodeEncoding) &&
    sameNumber(a.headerColor === null ? null : signedInt(a.headerColor),
      b.headerColor === null ? null : signedInt(b.headerColor)) &&
    a.starStatus === b.starStatus && a.archiveStatus === b.archiveStatus;
}

function isDuplicate(ctx: common.Context, existing: LoyaltyCard, card: LoyaltyCard,
  checksums: Map<string, string>): boolean {
  if (!sameCard(existing, card)) {
    return false;
  }
  for (const t of IMAGE_LOCATION_TYPES) {
    const name = cardImageFileName(existing.id, t);
    const bytes = readImageFile(ctx, name);
    const imported = checksums.get(name);
    if ((bytes !== null) !== (imported !== undefined)) {
      return false;
    }
    if (bytes !== null && imported !== sha1Hex(bytes)) {
      return false;
    }
  }
  return true;
}

/** Writes the data to the database; returns the imported ids that changed, to their new ids. */
async function saveAndDeduplicate(ctx: common.Context, db: CardDb, data: CatimaData,
  checksums: Map<string, string>, journal: ImportJournal): Promise<Map<number, number>> {
  const idMap = new Map<number, number>();
  for (const card of data.cards) {
    const existing = await db.getCard(card.id);
    if (existing === null) {
      const newId = await db.insertCard(card);
      journal.cardInserted(newId);
      if (newId !== card.id) {
        idMap.set(card.id, newId);
      }
    } else if (!isDuplicate(ctx, existing, card, checksums)) {
      const copy = card.copy();
      copy.id = -1;
      const newId = await db.insertCard(copy);
      journal.cardInserted(newId);
      idMap.set(card.id, newId);
    }
  }
  for (const group of data.groups) {
    const names = (await db.getGroups()).map((g: Group) => g.name);
    if (group.length > 0 && !names.includes(group)) {
      await db.addGroup(group);
      journal.groupAdded(group);
    }
  }
  const groupNames = (await db.getGroups()).map((g: Group) => g.name);
  for (const link of data.cardGroups) {
    const cardId = idMap.get(link.cardId) ?? link.cardId;
    if (!groupNames.includes(link.groupId)) {
      throw formatError(`Card ${link.cardId} links to unknown group ${link.groupId}`);
    }
    await journal.linksChanging(db, cardId);
    const current = await db.getCardGroups(cardId);
    if (!current.includes(link.groupId)) {
      current.push(link.groupId);
      await db.setCardGroups(cardId, current);
    }
  }
  return idMap;
}

/** Utils.getRenamedCardImageFileName. */
function renamedImageFileName(fileName: string, idMap: Map<number, number>): string | null {
  const m = CARD_IMAGE_FILENAME_REGEX.exec(fileName);
  if (m === null) {
    return null;
  }
  const id = Number(m[2]);
  return m[1] + String(idMap.get(id) ?? id) + m[3];
}

function startsWith(b: Uint8Array, offset: number, sig: number[]): boolean {
  return b.length >= offset + sig.length && sig.every((v: number, i: number) => b[offset + i] === v);
}

/** Whether the bytes are a picture Android's BitmapFactory decodes (PNG, JPEG, GIF, WebP or BMP). */
function isPicture(b: Uint8Array): boolean {
  return startsWith(b, 0, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) || startsWith(b, 0, [0xff, 0xd8, 0xff]) ||
    startsWith(b, 0, [0x47, 0x49, 0x46, 0x38]) || startsWith(b, 0, [0x42, 0x4d]) ||
    (startsWith(b, 0, [0x52, 0x49, 0x46, 0x46]) && startsWith(b, 8, [0x57, 0x45, 0x42, 0x50]));
}

/** CatimaImporter.importData on the bytes of a .zip backup or a bare catima.csv. */
export async function importCatima(ctx: common.Context, db: CardDb, bytes: Uint8Array, password: string,
  journal: ImportJournal): Promise<void> {
  let data: CatimaData | null = null;
  const images: ZipEntry[] = [];
  const checksums = new Map<string, string>();
  if (isZip(bytes)) {
    for (const e of await readZip(bytes, password)) {
      const fileName = lastPathSegment(e.name);
      if (fileName === 'catima.csv') {
        data = parseCatimaCsv(decodeUtf8(e.data));
      } else if (fileName.endsWith('.png')) {
        if (!CARD_IMAGE_FILENAME_REGEX.test(fileName)) {
          throw formatError(`Unexpected PNG file in import: ${fileName}`);
        }
        checksums.set(fileName, sha1Hex(e.data));
        images.push(new ZipEntry(fileName, e.data));
      } else {
        throw formatError(`Unexpected file in import: ${fileName}`);
      }
    }
  } else {
    data = parseCatimaCsv(decodeUtf8(bytes));
  }
  if (data === null) {
    throw formatError('No imported data');
  }
  const idMap = await saveAndDeduplicate(ctx, db, data, checksums, journal);
  for (const img of images) {
    const name = renamedImageFileName(img.name, idMap);
    if (name !== null) {
      journal.imageChanging(ctx, name);
      // Catima stores what decodes as a picture and deletes the file otherwise
      writeImageFile(ctx, name, isPicture(img.data) ? img.data : null);
    }
  }
}
