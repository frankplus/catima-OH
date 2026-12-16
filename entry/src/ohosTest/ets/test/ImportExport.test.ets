import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { describe, expect, it } from '@ohos/hypium';
import { CardDb, CardQuery } from '../../../main/ets/model/CardDb';
import { LoyaltyCard } from '../../../main/ets/model/LoyaltyCard';
import {
  ImageLocationType, cardImageFileName, deleteCardImages, existingCardImages, readCardImage, saveCardImage
} from '../../../main/ets/model/CardImages';
import { CardGroupLink, catimaCsv, parseCatimaCsv } from '../../../main/ets/model/importexport/CatimaCsv';
import {
  DataFormat, ImportError, exportBytes, importBytes
} from '../../../main/ets/model/importexport/ImportExport';
import { ZipEntry, readZip, writeZip } from '../../../main/ets/model/importexport/Zip';

const ctx: common.Context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().getApplicationContext();
const PNG: Uint8Array = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4]);

function hex(b: Uint8Array | null): string {
  if (b === null) {
    return 'null';
  }
  let s = '';
  for (let i = 0; i < b.length; i++) {
    s += (b[i] < 16 ? '0' : '') + b[i].toString(16);
  }
  return s;
}

function cardWithAllFields(id: number, note: string): LoyaltyCard {
  const c = new LoyaltyCard();
  c.id = id;
  c.store = 'Import test, "store"';
  c.note = note;
  c.validFrom = 1700000000000;
  c.expiry = 1800000000000;
  c.balance = '12.50';
  c.balanceType = 'EUR';
  c.cardId = '0123456789';
  c.barcodeId = '987';
  c.barcodeType = 'EAN_13';
  c.barcodeEncoding = 'UTF-8';
  c.headerColor = -14642227;
  c.starStatus = 1;
  c.lastUsed = 1700000123;
  c.archiveStatus = 1;
  return c;
}

function expectSameCard(got: LoyaltyCard | null, want: LoyaltyCard): void {
  expect(got !== null).assertTrue();
  if (got === null) {
    return;
  }
  expect(got.store).assertEqual(want.store);
  expect(got.note).assertEqual(want.note);
  expect(got.validFrom).assertEqual(want.validFrom);
  expect(got.expiry).assertEqual(want.expiry);
  expect(got.balance).assertEqual(want.balance);
  expect(got.balanceType).assertEqual(want.balanceType);
  expect(got.cardId).assertEqual(want.cardId);
  expect(got.barcodeId).assertEqual(want.barcodeId);
  expect(got.barcodeType).assertEqual(want.barcodeType);
  expect(got.barcodeEncoding).assertEqual(want.barcodeEncoding);
  expect(got.headerColor).assertEqual(want.headerColor);
  expect(got.starStatus).assertEqual(want.starStatus);
  expect(got.lastUsed).assertEqual(want.lastUsed);
  expect(got.archiveStatus).assertEqual(want.archiveStatus);
}

async function freeId(): Promise<number> {
  let id = 900000 + Math.floor(Math.random() * 90000);
  while ((await CardDb.getInstance().getCard(id)) !== null) {
    id++;
  }
  return id;
}

async function backup(cards: LoyaltyCard[], groups: string[], links: CardGroupLink[], images: ZipEntry[],
  password: string): Promise<Uint8Array> {
  const entries: ZipEntry[] = [new ZipEntry('catima.csv', new util.TextEncoder().encodeInto(
    catimaCsv(groups, cards, links)))];
  return writeZip(entries.concat(images), password);
}

async function importKind(bytes: Uint8Array, password: string): Promise<string> {
  try {
    await importBytes(ctx, bytes, DataFormat.Catima, password);
  } catch (e) {
    return e instanceof ImportError ? (e as ImportError).kind : 'other';
  }
  return 'none';
}

export default function importExportTest() {
  describe('ImportExport', () => {

    it('importsIntoFreeIdThenSkipsDuplicateThenRenumbersChanged', 0, async () => {
      await CardDb.getInstance().init(ctx);
      const db = CardDb.getInstance();
      const id = await freeId();
      const group = `import test ${id}`;
      const card = cardWithAllFields(id, 'note\n\nwith an empty line');
      const front = new ZipEntry(cardImageFileName(id, ImageLocationType.front), PNG);
      const zip = await backup([card], [group], [new CardGroupLink(id, group)], [front], 'secret');
      const before = await db.countCards();
      await importBytes(ctx, zip, DataFormat.Catima, 'secret');
      expectSameCard(await db.getCard(id), card);
      expect((await db.getCardGroups(id)).join('|')).assertEqual(group);
      expect(hex(readCardImage(ctx, id, ImageLocationType.front))).assertEqual(hex(PNG));
      expect(existingCardImages(ctx, id).join('|')).assertEqual('front');
      // the same backup again: an identical card is skipped
      await importBytes(ctx, zip, DataFormat.Catima, 'secret');
      expect(await db.countCards()).assertEqual(before + 1);
      // a changed card with a taken id gets a new id, with its picture and groups
      const changed = cardWithAllFields(id, 'changed');
      await importBytes(ctx, await backup([changed], [group], [new CardGroupLink(id, group)], [front], ''),
        DataFormat.Catima, '');
      expect(await db.countCards()).assertEqual(before + 2);
      const copies = (await db.getCards(new CardQuery())).filter((c: LoyaltyCard) => c.note === 'changed' &&
        c.store === changed.store && c.id !== id);
      expect(copies.length).assertEqual(1);
      const newId = copies[0].id;
      expectSameCard(copies[0], changed);
      expect((await db.getCardGroups(newId)).join('|')).assertEqual(group);
      expect(hex(readCardImage(ctx, newId, ImageLocationType.front))).assertEqual(hex(PNG));
      expect((await db.getCard(id))?.note).assertEqual(card.note);
      await db.deleteCards([id, newId]);
      deleteCardImages(ctx, id);
      deleteCardImages(ctx, newId);
      await db.deleteGroup(group);
    })

    it('rejectsPasswordsAndRollsBack', 0, async () => {
      await CardDb.getInstance().init(ctx);
      const db = CardDb.getInstance();
      const id = await freeId();
      const card = cardWithAllFields(id, 'rollback');
      const zip = await backup([card], [], [], [], 'right');
      expect(await importKind(zip, '')).assertEqual('password');
      expect(await importKind(zip, 'wrong')).assertEqual('badPassword');
      // a link to a group the backup does not hold fails after the card was written: it is undone
      const broken = await backup([card], [], [new CardGroupLink(id, `missing ${id}`)], [], '');
      expect(await importKind(broken, '')).assertEqual('format');
      expect(await db.getCard(id)).assertNull();
    })

    it('exportThenImportGivesTheSameCard', 0, async () => {
      await CardDb.getInstance().init(ctx);
      const db = CardDb.getInstance();
      const id = await freeId();
      const card = cardWithAllFields(id, 'exported\r\nnote');
      expect(await db.insertCard(card)).assertEqual(id);
      saveCardImage(ctx, id, ImageLocationType.icon, PNG);
      const bytes = await exportBytes(ctx, 'pw');
      const entries = await readZip(bytes, 'pw');
      expect(entries[0].name).assertEqual('catima.csv');
      const icon = entries.filter((e: ZipEntry) => e.name === `card_${id}_icon.png`);
      expect(icon.length).assertEqual(1);
      expect(hex(icon[0].data)).assertEqual(hex(PNG));
      const exported = parseCatimaCsv(util.TextDecoder.create('utf-8').decodeToString(entries[0].data))
        .cards.filter((c: LoyaltyCard) => c.id === id);
      expect(exported.length).assertEqual(1);
      expect(exported[0].note).assertEqual('exported\nnote'); // Catima's v2 reader turns CRLF into LF
      await db.deleteCards([id]);
      deleteCardImages(ctx, id);
      const before = await db.countCards();
      await importBytes(ctx, bytes, DataFormat.Catima, 'pw');
      expect(await db.countCards()).assertEqual(before + 1);
      const back = cardWithAllFields(id, 'exported\nnote');
      expectSameCard(await db.getCard(id), back);
      expect(hex(readCardImage(ctx, id, ImageLocationType.icon))).assertEqual(hex(PNG));
      await db.deleteCards([id]);
      deleteCardImages(ctx, id);
    })
  })
}
