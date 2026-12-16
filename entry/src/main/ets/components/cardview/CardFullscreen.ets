// The card view's full-screen modes: the barcode moved up on white with its height slider (Catima's
// fullscreen layout), and a picture of the card on its own (LoyaltyCardImageViewActivity: its name as the
// title, pinch to zoom and drag, a double tap to reset, the back arrow or Back to leave).
import { image } from '@kit.ImageKit';
import { Space, Type, AppColors } from '../../theme/Theme';
import { AppBar, IconButton, Icons } from '../../kit/Kit';
import { BarcodeImage } from '../BarcodeImage';

@ComponentV2
export struct BarcodeFullscreen {
  @Param barcodeValue: string = '';
  @Param format: string = '';
  @Param cardId: string = '';
  @Param zoom: number = 100;
  @Param sliderColor: ResourceColor = AppColors.brand;
  /** The slider moved; done: the user let go (store it). */
  @Event onZoom: (zoom: number, done: boolean) => void = () => {};
  @Event onClose: () => void = () => {};

  build() {
    Column({ space: Space.l }) {
      Blank()
      BarcodeImage({
        value: this.barcodeValue, format: this.format, eid: 'fullscreen_barcode',
        widthPercent: this.zoom, padded: false, onTap: () => { this.onClose(); }
      })
      Text(this.cardId)
        .fontSize(Type.subtitle)
        .fontColor($r('app.color.barcode_text'))
        .textAlign(TextAlign.Center)
        .width('100%')
      Blank()
      Row({ space: Space.s }) {
        Text($r('app.string.setBarcodeHeight'))
          .fontSize(Type.caption)
          .fontColor($r('app.color.barcode_text'))
        Slider({ value: this.zoom, min: 10, max: 100, step: 1 })
          .id('barcode_scaler')
          .layoutWeight(1)
          .selectedColor(this.sliderColor)
          .onChange((v: number, mode: SliderChangeMode) => {
            this.onZoom(Math.round(v), mode === SliderChangeMode.End || mode === SliderChangeMode.Click);
          })
        IconButton({ symbol: Icons.close, label: $r('app.string.port_exit_fullscreen'), eid: 'fullscreen_minimize',
          tint: $r('app.color.barcode_text'), onTap: () => { this.onClose(); } })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(Space.l)
    .backgroundColor($r('app.color.barcode_background'))
  }
}

@ComponentV2
export struct ImageFullscreen {
  @Param picture: image.PixelMap | null = null;
  @Param title: Resource = $r('app.string.frontImageDescription');
  @Local zoom: number = 1;
  @Local pinchStart: number = 1;
  @Local offsetX: number = 0;
  @Local offsetY: number = 0;
  private panStartX: number = 0;
  private panStartY: number = 0;
  @Event onClose: () => void = () => {};

  /** A double tap puts the picture back as it was (Catima's onDoubleTap). */
  private reset(): void {
    this.zoom = 1;
    this.offsetX = 0;
    this.offsetY = 0;
  }

  build() {
    Column() {
      AppBar({ title: this.title, titleId: 'fullscreen_image_title', backId: 'fullscreen_image_back',
        onBack: () => { this.onClose(); } })
      Stack() {
        if (this.picture !== null) {
          Image(this.picture)
            .id('fullscreen_image')
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .accessibilityText(this.title)
            .scale({ x: this.zoom, y: this.zoom })
            .translate({ x: this.offsetX, y: this.offsetY })
        }
      }
      .layoutWeight(1)
      .width('100%')
      .clip(true)
      .gesture(GestureGroup(GestureMode.Parallel,
        PinchGesture()
          .onActionStart(() => { this.pinchStart = this.zoom; })
          .onActionUpdate((e: GestureEvent) => { this.zoom = Math.min(5, Math.max(1, this.pinchStart * e.scale)); }),
        PanGesture()
          .onActionStart(() => {
            this.panStartX = this.offsetX;
            this.panStartY = this.offsetY;
          })
          .onActionUpdate((e: GestureEvent) => {
            this.offsetX = this.panStartX + e.offsetX;
            this.offsetY = this.panStartY + e.offsetY;
          }),
        TapGesture({ count: 2 }).onAction(() => { this.reset(); })
      ))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.background)
  }
}
