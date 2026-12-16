// Fidme's export, as Catima's FidmeImporter reads it: a .zip whose loyalty_programs.csv is a ';' separated
// CSV with the columns Retailer, Program, Added At, Reference, Firstname, Lastname.
// Each row becomes a new card: store = Retailer, card ID = Reference, note = the program, the date added and
// the holder's name on separate lines, no barcode type, a random tile colour. Rows without a Reference
// (Fidme drops it when a card expires) are skipped. No groups and no pictures.
import { CardDb } from '../CardDb';
import { LoyaltyCard } from '../LoyaltyCard';
import { CsvRecord, parseCsvWithHeader } from './Csv';
import { decodeUtf8 } from './CatimaFormat';
import { DEFAULT_ENCODING } from './CatimaCsv';
import { formatError } from './ImportError';
import { ImportJournal } from './ImportJournal';
import { javaTrim, signedInt } from './JavaValues';
import { isZip, readZip } from './Zip';

/** Catima's letter_tile_colors, from which Utils.getRandomHeaderColor picks. */
const TILE_COLORS: number[] = [0xFFF16364, 0xFFF58559, 0xFFF9A43E, 0xFF67BF74, 0xFF59A2BE, 0xFF2093CD, 0xFFAD62A7];

export function randomHeaderColor(): number {
  return signedInt(TILE_COLORS[Math.floor(Math.random() * TILE_COLORS.length)]);
}

function field(r: CsvRecord, key: string): string {
  return r.isMapped(key) ? r.get(key) : '';
}

/** The cards of a loyalty_programs.csv text; lastUsed is `nowSeconds`. */
export function parseFidmeCsv(text: string, nowSeconds: number): LoyaltyCard[] {
  const cards: LoyaltyCard[] = [];
  for (const r of parseCsvWithHeader(text, ';')) {
    const store = field(r, 'Retailer');
    if (store.length === 0) {
      throw formatError('No store listed, but is required');
    }
    const program = javaTrim(field(r, 'Program'));
    const addedAt = javaTrim(field(r, 'Added At'));
    const firstName = javaTrim(field(r, 'Firstname'));
    const lastName = javaTrim(field(r, 'Lastname'));
    const combinedName = javaTrim(`${firstName} ${lastName}`);
    let note = '';
    if (program.length > 0) {
      note += program + '\n';
    }
    if (addedAt.length > 0) {
      note += addedAt + '\n';
    }
    if (combinedName.length > 0) {
      note += combinedName + '\n';
    }
    const cardId = field(r, 'Reference');
    if (cardId.length === 0) {
      continue;
    }
    const c = new LoyaltyCard();
    c.store = store;
    c.note = javaTrim(note);
    c.balance = '0';
    c.cardId = cardId;
    c.barcodeEncoding = DEFAULT_ENCODING;
    c.headerColor = randomHeaderColor();
    c.lastUsed = nowSeconds;
    cards.push(c);
  }
  return cards;
}

/** FidmeImporter.importData on the bytes of the Fidme .zip. */
export async function importFidme(db: CardDb, bytes: Uint8Array, password: string,
  journal: ImportJournal): Promise<void> {
  let text = '';
  if (isZip(bytes)) {
    for (const e of await readZip(bytes, password)) {
      if (e.name === 'loyalty_programs.csv') {
        text += decodeUtf8(e.data);
      }
    }
  }
  if (text.length === 0) {
    throw formatError('Couldn\'t find loyalty_programs.csv in zip file or it is empty');
  }
  const cards = parseFidmeCsv(text, Math.floor(Date.now() / 1000));
  for (const c of cards) {
    journal.cardInserted(await db.insertCard(c));
  }
}
