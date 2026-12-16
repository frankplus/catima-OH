// The card being edited, field by field as the editor shows them; the tabs change it in place and the page
// saves it. `changed` is set by the first edit, so leaving asks only when there is something to lose.
import { image } from '@kit.ImageKit';
import { LoyaltyCard } from '../../model/LoyaltyCard';
import { ImageLocationType } from '../../model/CardImages';
import { formatBalanceValue } from '../../common/CardFormat';

@ObservedV2
export class EditDraft {
  @Trace store: string = '';
  @Trace note: string = '';
  @Trace cardId: string = '';
  /** null: the barcode carries the card ID. */
  @Trace barcodeId: string | null = null;
  /** null: no barcode. */
  @Trace barcodeType: string | null = null;
  @Trace barcodeEncoding: string | null = null;
  @Trace balanceText: string = '0';
  @Trace currency: string | null = null;
  @Trace validFrom: number | null = null;
  @Trace expiry: number | null = null;
  @Trace headerColor: number | null = null;
  /** The pictures as the editor shows them; null: none. */
  @Trace front: image.PixelMap | null = null;
  @Trace back: image.PixelMap | null = null;
  @Trace icon: image.PixelMap | null = null;
  /** The picture types set or removed since the card was loaded: the save writes these. */
  @Trace imagesChanged: ImageLocationType[] = [];
  /** The names of the groups the card is in. */
  @Trace groups: string[] = [];
  @Trace changed: boolean = false;
  @Trace storeError: boolean = false;
  @Trace cardIdError: boolean = false;
  @Trace balanceError: boolean = false;

  static from(card: LoyaltyCard): EditDraft {
    const d = new EditDraft();
    d.store = card.store;
    d.note = card.note;
    d.cardId = card.cardId;
    d.barcodeId = card.barcodeId !== null && card.barcodeId.length > 0 ? card.barcodeId : null;
    d.barcodeType = card.barcodeType !== null && card.barcodeType.length > 0 ? card.barcodeType : null;
    d.barcodeEncoding = card.barcodeEncoding;
    d.currency = card.balanceType;
    d.balanceText = formatBalanceValue(card.balance, card.balanceType);
    d.validFrom = card.validFrom;
    d.expiry = card.expiry;
    d.headerColor = card.headerColor;
    return d;
  }

  barcodeValue(): string {
    return this.barcodeId !== null ? this.barcodeId : this.cardId;
  }

  imageOf(type: ImageLocationType): image.PixelMap | null {
    if (type === ImageLocationType.front) {
      return this.front;
    }
    return type === ImageLocationType.back ? this.back : this.icon;
  }

  /** Sets (or, with null, removes) a picture; the save writes it. */
  setImage(type: ImageLocationType, pm: image.PixelMap | null): void {
    if (type === ImageLocationType.front) {
      this.front = pm;
    } else if (type === ImageLocationType.back) {
      this.back = pm;
    } else {
      this.icon = pm;
    }
    if (!this.imagesChanged.includes(type)) {
      this.imagesChanged.push(type);
    }
    this.touch();
  }

  inGroup(name: string): boolean {
    return this.groups.includes(name);
  }

  toggleGroup(name: string): void {
    this.groups = this.inGroup(name) ? this.groups.filter((g: string) => g !== name) : this.groups.concat([name]);
    this.touch();
  }

  touch(): void {
    this.changed = true;
  }
}
