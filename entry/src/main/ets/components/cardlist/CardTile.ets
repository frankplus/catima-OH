// One card of the home grid, as Catima's loyalty_card_layout: the thumbnail in the card's header colour with
// its name, the star and archive badges, then the note and the details the display options show.
import { AppColors, Radius, Size, Space, Type } from '../../theme/Theme';
import { Icons } from '../../kit/Kit';
import {
  colorString, foregroundColorOf, formatBalance, hasExpired, headerColorOf, isNotYetValid, hostContext
} from '../../common/CardFormat';

@ComponentV2
export struct CardTile {
  @Param index: number = 0;
  @Param store: string = '';
  @Param note: string = '';
  @Param cardId: string = '';
  @Param balance: string = '0';
  @Param balanceType: string | null = null;
  @Param validFrom: number | null = null;
  @Param expiry: number | null = null;
  @Param headerColor: number = 0;
  @Param starred: boolean = false;
  @Param archived: boolean = false;
  @Param selected: boolean = false;
  @Param showNote: boolean = true;
  @Param showCardId: boolean = false;
  @Param showBalance: boolean = true;
  @Param showValidity: boolean = true;
  /** The card's icon image (a file path), shown instead of the name on the colour; '' when it has none. */
  @Param iconUri: string = '';
  @Param nameBelowThumbnail: boolean = false;
  @Event onTap: () => void = () => {};
  @Event onLongPress: () => void = () => {};

  private dateText(ms: number): string {
    return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium' }).format(new Date(ms));
  }

  private balanceText(): string {
    return formatBalance(hostContext(this.getUIContext()), this.balance, this.balanceType);
  }

  private hasBalance(): boolean {
    const n = Number(this.balance);
    return !Number.isNaN(n) && n !== 0;
  }

  private hasDetails(): boolean {
    return (this.showNote && this.note.length > 0) || (this.showCardId && this.cardId.length > 0) ||
      (this.showBalance && this.hasBalance()) || (this.showValidity && (this.validFrom !== null || this.expiry !== null));
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.iconUri.length > 0) {
          Image(this.iconUri)
            .id(`card_icon_${this.index}`)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .backgroundColor(colorString(this.headerColor))
        } else {
          Text(this.store)
            .id(`card_title_${this.index}`)
            .width('100%')
            .height('100%')
            .padding(Space.m)
            .fontSize(Type.title)
            .fontWeight(FontWeight.Medium)
            .fontColor(foregroundColorOf(this.headerColor))
            .textAlign(TextAlign.Center)
            .maxLines(3)
            .minFontSize(12)
            .maxFontSize(28)
            .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .backgroundColor(colorString(this.headerColor))
        }
        if (this.selected) {
          Stack() {
            SymbolGlyph(Icons.checkCircleFilled)
              .fontSize(Size.icon * 2)
              .fontColor([$r('app.color.card_badge_icon')])
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.card_selected_scrim'))
        }
        Column({ space: Space.xs }) {
          if (this.starred) {
            TileBadge({ symbol: Icons.starFilled, eid: `card_star_${this.index}` })
          }
          if (this.archived) {
            TileBadge({ symbol: Icons.archive, eid: `card_archived_${this.index}` })
          }
        }
        .padding(Space.xs)
      }
      .width('100%')
      .aspectRatio(1.586)
      .borderRadius(Radius.m)
      .clip(true)

      if (this.nameBelowThumbnail && this.iconUri.length > 0) {
        Text(this.store)
          .width('100%')
          .fontSize(Type.body)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.textPrimary)
          .textAlign(TextAlign.Center)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ top: Space.xs, left: Space.s, right: Space.s })
      }

      if (this.hasDetails()) {
        Column() {
          if (this.showNote && this.note.length > 0) {
            Text(this.note)
              .id(`card_note_${this.index}`)
              .width('100%')
              .fontSize(Type.secondary)
              .fontColor(AppColors.textPrimary)
              .maxLines(5)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: Space.s, right: Space.s, bottom: Space.xs })
          }
          if (this.showCardId && this.cardId.length > 0) {
            DetailLine({ symbol: Icons.card, text: this.cardId, warn: false, eid: `card_id_${this.index}` })
          }
          if (this.showBalance && this.hasBalance()) {
            DetailLine({ symbol: Icons.wallet, text: this.balanceText(), warn: false, eid: `card_balance_${this.index}` })
          }
          if (this.showValidity && this.validFrom !== null) {
            DetailLine({ symbol: Icons.calendar, text: this.dateText(this.validFrom), warn: isNotYetValid(this.validFrom), eid: `card_valid_${this.index}` })
          }
          if (this.showValidity && this.expiry !== null) {
            DetailLine({ symbol: Icons.clock, text: this.dateText(this.expiry), warn: hasExpired(this.expiry), eid: `card_expiry_${this.index}` })
          }
        }
        .width('100%')
        .padding({ top: Space.s, bottom: Space.xs })
      }
    }
    .id(`card_row_${this.index}`)
    .width('100%')
    .backgroundColor(this.selected ? AppColors.brandSoft : AppColors.surface)
    .borderRadius(Radius.l)
    .clip(true)
    .padding(Space.xs)
    .accessibilityText(this.store)
    .onClick(() => { this.onTap(); })
    .gesture(LongPressGesture().onAction(() => { this.onLongPress(); }))
  }
}

/** A detail of a tile: an icon and one line of text, in the danger colour when it is out of date. */
@ComponentV2
struct DetailLine {
  @Param @Require symbol: Resource;
  @Param text: string = '';
  @Param warn: boolean = false;
  @Param eid: string = '';

  build() {
    Row({ space: Space.xs }) {
      SymbolGlyph(this.symbol)
        .fontSize(Type.caption)
        .fontColor([this.warn ? AppColors.danger : AppColors.iconSecondary])
      Text(this.text)
        .id(this.eid)
        .fontSize(Type.secondary)
        .fontColor(this.warn ? AppColors.danger : AppColors.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: Space.s, right: Space.s, bottom: Space.xs })
  }
}

/** The star or archive mark on a tile's thumbnail. */
@ComponentV2
struct TileBadge {
  @Param @Require symbol: Resource;
  @Param eid: string = '';

  build() {
    Stack() {
      SymbolGlyph(this.symbol)
        .fontSize(Size.icon)
        .fontColor([$r('app.color.card_badge_icon')])
    }
    .id(this.eid)
    .width(Size.tap)
    .height(Size.tap)
    .borderRadius(Size.tap / 2)
    .backgroundColor($r('app.color.card_badge_background'))
  }
}
