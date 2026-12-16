// The card view's header (Catima's icon_container): the card's thumbnail picture when it has one, on black or
// white as the header colour asks, else its name on the header colour. A tap opens the picture (without one,
// a hint that a long press edits it); a long press opens the editor.
import { image } from '@kit.ImageKit';
import { Radius, Space, Type } from '../../theme/Theme';
import { colorString, foregroundColorOf } from '../../common/CardFormat';
import { thumbnailFit } from '../../common/CardImageIO';

@ComponentV2
export struct CardHeader {
  @Param store: string = '';
  @Param color: number = 0;
  @Param icon: image.PixelMap | null = null;
  @Event onTap: () => void = () => {};
  @Event onLongPress: () => void = () => {};

  build() {
    if (this.icon !== null) {
      Image(this.icon)
        .id('card_header')
        .width('100%')
        .aspectRatio(1.586)
        .objectFit(thumbnailFit(this.icon))
        .backgroundColor(foregroundColorOf(this.color))
        .borderRadius(Radius.m)
        .clip(true)
        .draggable(false)
        .accessibilityText($r('app.string.thumbnailDescription'))
        .onClick(() => { this.onTap(); })
        .gesture(LongPressGesture().onAction(() => { this.onLongPress(); }))
    } else {
      Text(this.store)
        .id('card_header')
        .width('100%')
        .aspectRatio(1.586)
        .padding(Space.l)
        .fontSize(Type.display)
        .minFontSize(16)
        .maxFontSize(56)
        .maxLines(2)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center)
        .fontColor(foregroundColorOf(this.color))
        .backgroundColor(colorString(this.color))
        .borderRadius(Radius.m)
        .onClick(() => { this.onTap(); })
        .gesture(LongPressGesture().onAction(() => { this.onLongPress(); }))
    }
  }
}
