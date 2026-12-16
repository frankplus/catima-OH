// A loyalty card, with the fields of Catima's `cards` table (DBHelper.LoyaltyCardDbIds).
// Dates are milliseconds since the epoch (null: not set); the balance is a decimal kept as text;
// balanceType is an ISO 4217 currency code, or null for points; barcodeId null means "same as cardId";
// barcodeType is a CatimaBarcode format name, or null for a card without a barcode;
// headerColor is a 32-bit ARGB integer, or null for the colour derived from the store name.

export interface LoyaltyCardData {
  id: number;
  store: string;
  note: string;
  validFrom: number | null;
  expiry: number | null;
  balance: string;
  balanceType: string | null;
  cardId: string;
  barcodeId: string | null;
  barcodeType: string | null;
  barcodeEncoding: string | null;
  headerColor: number | null;
  starStatus: number;
  lastUsed: number;
  zoomLevel: number;
  zoomLevelWidth: number;
  archiveStatus: number;
}

export class LoyaltyCard {
  id: number = -1;
  store: string = '';
  note: string = '';
  validFrom: number | null = null;
  expiry: number | null = null;
  balance: string = '0';
  balanceType: string | null = null;
  cardId: string = '';
  barcodeId: string | null = null;
  barcodeType: string | null = null;
  barcodeEncoding: string | null = null;
  headerColor: number | null = null;
  starStatus: number = 0;
  lastUsed: number = 0;
  zoomLevel: number = 100;
  zoomLevelWidth: number = 100;
  archiveStatus: number = 0;

  /** The value the barcode encodes: the barcode value when it differs from the card ID. */
  barcodeValue(): string {
    return this.barcodeId !== null && this.barcodeId.length > 0 ? this.barcodeId : this.cardId;
  }

  isStarred(): boolean {
    return this.starStatus !== 0;
  }

  isArchived(): boolean {
    return this.archiveStatus !== 0;
  }

  hasBalance(): boolean {
    const n = Number(this.balance);
    return !Number.isNaN(n) && n !== 0;
  }

  toJSON(): LoyaltyCardData {
    return {
      id: this.id, store: this.store, note: this.note, validFrom: this.validFrom, expiry: this.expiry,
      balance: this.balance, balanceType: this.balanceType, cardId: this.cardId, barcodeId: this.barcodeId,
      barcodeType: this.barcodeType, barcodeEncoding: this.barcodeEncoding, headerColor: this.headerColor,
      starStatus: this.starStatus, lastUsed: this.lastUsed, zoomLevel: this.zoomLevel,
      zoomLevelWidth: this.zoomLevelWidth, archiveStatus: this.archiveStatus
    };
  }

  static fromJSON(d: LoyaltyCardData): LoyaltyCard {
    const c = new LoyaltyCard();
    c.id = d.id ?? -1;
    c.store = d.store ?? '';
    c.note = d.note ?? '';
    c.validFrom = d.validFrom ?? null;
    c.expiry = d.expiry ?? null;
    c.balance = d.balance ?? '0';
    c.balanceType = d.balanceType ?? null;
    c.cardId = d.cardId ?? '';
    c.barcodeId = d.barcodeId ?? null;
    c.barcodeType = d.barcodeType ?? null;
    c.barcodeEncoding = d.barcodeEncoding ?? null;
    c.headerColor = d.headerColor ?? null;
    c.starStatus = d.starStatus ?? 0;
    c.lastUsed = d.lastUsed ?? 0;
    c.zoomLevel = d.zoomLevel ?? 100;
    c.zoomLevelWidth = d.zoomLevelWidth ?? 100;
    c.archiveStatus = d.archiveStatus ?? 0;
    return c;
  }

  copy(): LoyaltyCard {
    return LoyaltyCard.fromJSON(this.toJSON());
  }
}

/** A group of cards: its name is its id, as in Catima's `groups` table. */
export class Group {
  name: string = '';
  order: number = 0;

  constructor(name: string, order: number) {
    this.name = name;
    this.order = order;
  }
}
