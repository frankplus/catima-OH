// The card view's main area (LoyaltyCardImageNavigator + LoyaltyCardMainImageRenderer): it shows one of the
// barcode, the front picture and the back picture, in that order, whichever the card has. The chevrons beside
// it go to the previous and next one (shown only where there is one); a long press on it goes to the next,
// wrapping round. The line under it is the card ID under the barcode, the picture's name under a picture. With
// nothing to show, the card ID alone fills the area. A tap opens the barcode or the picture full screen.
import { image } from '@kit.ImageKit';
import { Radius, Size, Space, Type, AppColors } from '../../theme/Theme';
import { IconButton, Icons } from '../../kit/Kit';
import { BarcodeImage } from '../BarcodeImage';

export enum CardMediaType {
  barcode = 'barcode',
  front = 'front',
  back = 'back'
}

/** What the area can show for this card, in Catima's order. */
export function cardMediaTypes(hasBarcode: boolean, front: image.PixelMap | null,
  back: image.PixelMap | null): CardMediaType[] {
  const out: CardMediaType[] = [];
  if (hasBarcode) {
    out.push(CardMediaType.barcode);
  }
  if (front !== null) {
    out.push(CardMediaType.front);
  }
  if (back !== null) {
    out.push(CardMediaType.back);
  }
  return out;
}

const SIDE = 50;

/** A chevron beside the area; its place stays empty where there is nothing that way (Catima's INVISIBLE). */
@ComponentV2
struct MediaChevron {
  @Param shown: boolean = false;
  @Param symbol: Resource = Icons.chevronRight;
  @Param label: Resource = $r('app.string.cardview_next_image');
  @Param eid: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Stack() {
      if (this.shown) {
        IconButton({ symbol: this.symbol, label: this.label, eid: this.eid, onTap: () => { this.onTap(); } })
      }
    }
    .width(SIDE)
    .height(Size.tap)
  }
}

@ComponentV2
export struct CardMedia {
  @Param barcodeValue: string = '';
  @Param format: string = '';
  @Param hasBarcode: boolean = false;
  @Param cardId: string = '';
  @Param front: image.PixelMap | null = null;
  @Param back: image.PixelMap | null = null;
  /** The index into cardMediaTypes(...) shown; the page keeps it in range. */
  @Param index: number = 0;
  @Event onIndex: (i: number) => void = () => {};
  @Event onOpen: (t: CardMediaType) => void = () => {};
  @Event onCardIdTap: () => void = () => {};
  @Event onCardIdLongPress: () => void = () => {};

  private types(): CardMediaType[] {
    return cardMediaTypes(this.hasBarcode, this.front, this.back);
  }

  private current(): CardMediaType | null {
    const t = this.types();
    return t.length === 0 ? null : t[Math.min(this.index, t.length - 1)];
  }

  private next(): void {
    const n = this.types().length;
    if (n > 1) {
      this.onIndex((this.index + 1) % n);
    }
  }

  private isImage(): boolean {
    const c = this.current();
    return c === CardMediaType.front || c === CardMediaType.back;
  }

  build() {
    Row() {
      MediaChevron({
        shown: this.index > 0, symbol: Icons.chevronLeft, label: $r('app.string.cardview_previous_image'),
        eid: 'main_left_button', onTap: () => { this.onIndex(this.index - 1); }
      })
      Column({ space: Space.s }) {
        if (this.current() === CardMediaType.barcode) {
          BarcodeImage({
            value: this.barcodeValue, format: this.format, eid: 'main_barcode',
            fill: true, padded: false, onTap: () => { this.onOpen(CardMediaType.barcode); }
          })
            .layoutWeight(1)
            .gesture(LongPressGesture().onAction(() => { this.next(); }))
        } else if (this.current() === CardMediaType.front) {
          Image(this.front)
            .id('card_front_image')
            .width('100%')
            .layoutWeight(1)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .accessibilityText($r('app.string.frontImageDescription'))
            .onClick(() => { this.onOpen(CardMediaType.front); })
            .gesture(LongPressGesture().onAction(() => { this.next(); }))
        } else if (this.current() === CardMediaType.back) {
          Image(this.back)
            .id('card_back_image')
            .width('100%')
            .layoutWeight(1)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .accessibilityText($r('app.string.backImageDescription'))
            .onClick(() => { this.onOpen(CardMediaType.back); })
            .gesture(LongPressGesture().onAction(() => { this.next(); }))
        }
        if (this.isImage()) {
          Text(this.current() === CardMediaType.front ? $r('app.string.frontImageDescription') :
            $r('app.string.backImageDescription'))
            .id('main_image_description')
            .width('100%')
            .constraintSize({ minHeight: 24 })
            .fontSize(Type.subtitle)
            .fontColor(AppColors.textSecondary)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Text(this.cardId)
            .id('card_id_text')
            .width('100%')
            .constraintSize({ minHeight: 32 })
            .fontSize(this.hasBarcode ? Type.subtitle : Type.display)
            .fontColor($r('app.color.barcode_text'))
            .textAlign(TextAlign.Center)
            .maxLines(this.hasBarcode ? 2 : 6)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(this.hasBarcode ? 0 : 1)
            .onClick(() => { this.onCardIdTap(); })
            .gesture(LongPressGesture().onAction(() => { this.onCardIdLongPress(); }))
        }
      }
      .layoutWeight(1)
      .height('100%')
      .padding(Space.m)
      .backgroundColor(this.isImage() ? Color.Transparent : $r('app.color.barcode_background'))
      .borderRadius(Radius.m)
      MediaChevron({
        shown: this.index < this.types().length - 1, symbol: Icons.chevronRight,
        label: $r('app.string.cardview_next_image'), eid: 'main_right_button',
        onTap: () => { this.onIndex(this.index + 1); }
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 60 - SIDE, right: 60 - SIDE })
  }
}
