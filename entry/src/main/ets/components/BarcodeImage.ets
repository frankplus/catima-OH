// A barcode drawn from its value and format, black on white, crisp at any size. Square codes keep their
// square; a 1D code or PDF 417 is drawn as a strip. `scale` (10..100) is the share of the width it takes.
import { image } from '@kit.ImageKit';
import { isOneDimensional, isSquare, renderBarcode } from '../model/CatimaBarcode';
import { Space } from '../theme/Theme';

@ComponentV2
export struct BarcodeImage {
  @Param value: string = '';
  @Param format: string = '';
  @Param eid: string = '';
  @Param widthPercent: number = 100;
  @Param padded: boolean = true;
  /** Fill the height given (the card view's barcode area) instead of keeping a fixed shape. */
  @Param fill: boolean = false;
  @Local pixels: image.PixelMap | undefined = undefined;
  @Event onTap: () => void = () => {};

  aboutToAppear(): void {
    this.draw();
  }

  @Monitor('value', 'format')
  onChange(): void {
    this.draw();
  }

  private draw(): void {
    const old = this.pixels;
    this.pixels = renderBarcode(this.value, this.format, isOneDimensional(this.format) ? 3 : 8) ?? undefined;
    old?.release();
  }

  aboutToDisappear(): void {
    this.pixels?.release();
  }

  private ratio(): number {
    if (isSquare(this.format)) {
      return 1;
    }
    return isOneDimensional(this.format) ? 2.2 : 3;
  }

  build() {
    Stack() {
      if (this.pixels !== undefined) {
        if (this.fill) {
          Image(this.pixels)
            .width(`${this.widthPercent}%`)
            .height(isOneDimensional(this.format) ? `${this.widthPercent}%` : '100%')
            .objectFit(isOneDimensional(this.format) ? ImageFit.Fill : ImageFit.Contain)
            .interpolation(ImageInterpolation.None)
            .draggable(false)
        } else {
        Image(this.pixels)
          .width(`${this.widthPercent}%`)
          .aspectRatio(this.ratio())
          .objectFit(isOneDimensional(this.format) ? ImageFit.Fill : ImageFit.Contain)
          .interpolation(ImageInterpolation.None)
          .draggable(false)
        }
      }
    }
    .id(this.eid)
    .width('100%')
    .padding(this.padded ? Space.m : 0)
    .backgroundColor($r('app.color.barcode_background'))
    .onClick(() => { this.onTap(); })
  }
}
