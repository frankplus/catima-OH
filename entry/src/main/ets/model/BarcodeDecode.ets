// Reading a barcode from luminance data with zxing, in a worker of the task pool. Returns [text, format]
// (format as Catima names it), or [] when nothing was found. 1D codes held across a portrait camera frame
// are found by trying the frame turned a quarter too.
import {
  BarcodeFormat, BinaryBitmap, DecodeHintType, GlobalHistogramBinarizer, HybridBinarizer, InvertedLuminanceSource,
  LuminanceSource, MultiFormatReader, Result, RGBLuminanceSource
} from '@ohos/zxing';
import { image } from '@kit.ImageKit';
import { taskpool } from '@kit.ArkTS';
import { formatName } from './CatimaBarcode';

@Concurrent
export function decodeLuminance(lum: Uint8ClampedArray, width: number, height: number, tryRotated: boolean): string[] {
  const reader = new MultiFormatReader();
  const hints: Map<DecodeHintType, Object> = new Map();
  const formats: BarcodeFormat[] = [
    BarcodeFormat.AZTEC, BarcodeFormat.CODE_39, BarcodeFormat.CODE_93, BarcodeFormat.CODE_128, BarcodeFormat.CODABAR,
    BarcodeFormat.DATA_MATRIX, BarcodeFormat.EAN_8, BarcodeFormat.EAN_13, BarcodeFormat.ITF, BarcodeFormat.PDF_417,
    BarcodeFormat.QR_CODE, BarcodeFormat.UPC_A, BarcodeFormat.UPC_E
  ];
  hints.set(DecodeHintType.POSSIBLE_FORMATS, formats);
  hints.set(DecodeHintType.TRY_HARDER, true);
  reader.setHints(hints);

  const attempt = (src: LuminanceSource): Result | null => {
    const bitmaps: BinaryBitmap[] = [
      new BinaryBitmap(new HybridBinarizer(src)),
      new BinaryBitmap(new HybridBinarizer(new InvertedLuminanceSource(src))),
      new BinaryBitmap(new GlobalHistogramBinarizer(src))
    ];
    for (const b of bitmaps) {
      try {
        return reader.decodeWithState(b);
      } catch (e) {
        reader.reset();
      }
    }
    return null;
  };

  let result = attempt(new RGBLuminanceSource(lum, width, height));
  if (result === null && tryRotated) {
    const rotated = new Uint8ClampedArray(width * height);
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        rotated[x * height + (height - 1 - y)] = lum[y * width + x];
      }
    }
    result = attempt(new RGBLuminanceSource(rotated, height, width));
  }
  if (result === null) {
    return [];
  }
  const name = formatName(result.getBarcodeFormat());
  return name === null ? [] : [result.getText(), name];
}

export interface DecodedBarcode {
  text: string;
  format: string;
}

export async function decodeInPool(lum: Uint8ClampedArray, width: number, height: number,
  tryRotated: boolean): Promise<DecodedBarcode | null> {
  const r = await taskpool.execute(decodeLuminance, lum, width, height, tryRotated) as string[];
  return r.length === 2 ? { text: r[0], format: r[1] } : null;
}

/** The barcode in a picture file (from the gallery), or null. */
export async function decodeImageFile(fd: number): Promise<DecodedBarcode | null> {
  const source = image.createImageSource(fd);
  try {
    const info = await source.getImageInfo();
    const scale = Math.min(1, 1600 / Math.max(info.size.width, info.size.height));
    const pm = await source.createPixelMap({
      desiredSize: { width: Math.round(info.size.width * scale), height: Math.round(info.size.height * scale) },
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    });
    const size = (await pm.getImageInfo()).size;
    const buf = new ArrayBuffer(pm.getPixelBytesNumber());
    await pm.readPixelsToBuffer(buf);
    await pm.release();
    const rgba = new Uint8Array(buf);
    const stride = Math.floor(rgba.length / size.height);
    const lum = new Uint8ClampedArray(size.width * size.height);
    for (let y = 0; y < size.height; y++) {
      for (let x = 0; x < size.width; x++) {
        const i = y * stride + x * 4;
        lum[y * size.width + x] = (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) >> 8;
      }
    }
    return await decodeInPool(lum, size.width, size.height, true);
  } finally {
    await source.release();
  }
}
