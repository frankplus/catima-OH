// The editor's "Photos" tab: the front and the back picture of the card side by side, each a card with the
// picture (a camera on the accent colour while there is none) over its name. Tapping one opens its options.
import { image } from '@kit.ImageKit';
import { AppColors, Radius, Size, Space, Type } from '../../theme/Theme';
import { Icons } from '../../kit/Kit';
import { ImageLocationType } from '../../model/CardImages';
import { EditDraft } from './EditDraft';

@ComponentV2
struct PhotoSlot {
  @Param picture: image.PixelMap | null = null;
  @Param label: Resource = $r('app.string.frontImageDescription');
  @Param eid: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Column({ space: Space.xs }) {
      if (this.picture !== null) {
        Image(this.picture)
          .width('100%')
          .constraintSize({ minHeight: 50 })
          .objectFit(ImageFit.Contain)
      } else {
        Stack() {
          SymbolGlyph(Icons.camera).fontSize(Size.icon).fontColor([AppColors.onBrand])
        }
        .width('100%')
        .height(Size.row * 2)
        .backgroundColor(AppColors.brand)
      }
      Text(this.label)
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontSize(Type.subtitle)
        .fontColor(AppColors.textPrimary)
        .padding({ left: Space.s, right: Space.s, bottom: Space.xs })
    }
    .id(this.eid)
    .layoutWeight(1)
    .backgroundColor(AppColors.surface)
    .borderRadius(Radius.m)
    .clip(true)
    .borderWidth(1)
    .borderColor(AppColors.divider)
    .accessibilityText(this.label)
    .onClick(() => { this.onTap(); })
  }
}

@ComponentV2
export struct PhotosFields {
  @Param @Require draft: EditDraft;
  @Event onPick: (type: ImageLocationType) => void = () => {};

  build() {
    Row({ space: Space.m }) {
      PhotoSlot({
        picture: this.draft.front, label: $r('app.string.frontImageDescription'), eid: 'front_image_holder',
        onTap: () => { this.onPick(ImageLocationType.front); }
      })
      PhotoSlot({
        picture: this.draft.back, label: $r('app.string.backImageDescription'), eid: 'back_image_holder',
        onTap: () => { this.onPick(ImageLocationType.back); }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(Space.l)
  }
}
