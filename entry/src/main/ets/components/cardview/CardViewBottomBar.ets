// The card view's bottom bar, in the card's header colour darkened a tenth as in the original: previous,
// info, update balance and next.
import { Size, Space } from '../../theme/Theme';
import { IconButton, Icons } from '../../kit/Kit';
import { colorString, foregroundColorOf } from '../../common/CardFormat';

/** The colour blended 10% towards black (ColorUtils.blendARGB(color, BLACK, 0.1)). */
export function darkened(argb: number): number {
  const ch = (shift: number): number => Math.round(((argb >>> shift) & 0xFF) * 0.9);
  return ((0xFF << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0)) >>> 0;
}

@ComponentV2
export struct CardViewBottomBar {
  @Param color: number = 0;
  @Param showNavigation: boolean = false;
  @Param showInfo: boolean = false;
  @Param showBalance: boolean = false;
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};
  @Event onInfo: () => void = () => {};
  @Event onBalance: () => void = () => {};

  build() {
    Row({ space: Space.s }) {
      if (this.showNavigation) {
        IconButton({ symbol: Icons.chevronLeft, label: $r('app.string.previousCard'), eid: 'previous_card',
          tint: foregroundColorOf(darkened(this.color)), onTap: () => { this.onPrevious(); } })
      }
      if (this.showInfo) {
        IconButton({ symbol: Icons.info, label: $r('app.string.showMoreInfo'), eid: 'card_info',
          tint: foregroundColorOf(darkened(this.color)), onTap: () => { this.onInfo(); } })
      }
      if (this.showBalance) {
        IconButton({ symbol: Icons.wallet, label: $r('app.string.updateBalance'), eid: 'update_balance',
          tint: foregroundColorOf(darkened(this.color)), onTap: () => { this.onBalance(); } })
      }
      Blank()
      if (this.showNavigation) {
        IconButton({ symbol: Icons.chevronRight, label: $r('app.string.nextCard'), eid: 'next_card',
          tint: foregroundColorOf(darkened(this.color)), onTap: () => { this.onNext(); } })
      }
    }
    .width('100%')
    .height(Size.row + Space.l)
    .padding({ left: Space.s, right: 96 })
    .backgroundColor(colorString(darkened(this.color)))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
