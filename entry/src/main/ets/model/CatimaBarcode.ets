// The barcode formats Catima supports (CatimaBarcode.java), in its order, with its display names,
// and drawing one into a PixelMap with zxing.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errText } from '../common/Log';
import { BarcodeFormat, BitMatrix, EncodeHintType, MultiFormatWriter } from '@ohos/zxing';
import { image } from '@kit.ImageKit';

export const BARCODE_FORMATS: string[] = [
  'AZTEC', 'CODE_39', 'CODE_93', 'CODE_128', 'CODABAR', 'DATA_MATRIX', 'EAN_8', 'EAN_13', 'ITF', 'PDF_417',
  'QR_CODE', 'UPC_A', 'UPC_E'
];

export const BARCODE_PRETTY_NAMES: string[] = [
  'Aztec', 'Code 39', 'Code 93', 'Code 128', 'Codabar', 'Data Matrix', 'EAN 8', 'EAN 13', 'ITF', 'PDF 417',
  'QR Code', 'UPC A', 'UPC E'
];

export function prettyName(format: string): string {
  const i = BARCODE_FORMATS.indexOf(format);
  return i >= 0 ? BARCODE_PRETTY_NAMES[i] : format;
}

export function isSupportedFormat(format: string | null): boolean {
  return format !== null && BARCODE_FORMATS.includes(format);
}

/** Square codes are drawn in a square box, the others as a wide strip. */
export function isSquare(format: string): boolean {
  return format === 'AZTEC' || format === 'QR_CODE' || format === 'DATA_MATRIX';
}

export function isOneDimensional(format: string): boolean {
  return !isSquare(format) && format !== 'PDF_417';
}

function zxingFormat(format: string): BarcodeFormat {
  switch (format) {
    case 'AZTEC': return BarcodeFormat.AZTEC;
    case 'CODE_39': return BarcodeFormat.CODE_39;
    case 'CODE_93': return BarcodeFormat.CODE_93;
    case 'CODE_128': return BarcodeFormat.CODE_128;
    case 'CODABAR': return BarcodeFormat.CODABAR;
    case 'DATA_MATRIX': return BarcodeFormat.DATA_MATRIX;
    case 'EAN_8': return BarcodeFormat.EAN_8;
    case 'EAN_13': return BarcodeFormat.EAN_13;
    case 'ITF': return BarcodeFormat.ITF;
    case 'PDF_417': return BarcodeFormat.PDF_417;
    case 'QR_CODE': return BarcodeFormat.QR_CODE;
    case 'UPC_A': return BarcodeFormat.UPC_A;
    default: return BarcodeFormat.UPC_E;
  }
}

/** The name Catima stores for a format zxing reports; null when Catima does not support it. */
export function formatName(format: BarcodeFormat): string | null {
  for (const f of BARCODE_FORMATS) {
    if (zxingFormat(f) === format) {
      return f;
    }
  }
  return null;
}

/** zxing's matrix for the value, or null when the value cannot be carried by that format. */
export function encodeMatrix(value: string, format: string): BitMatrix | null {
  if (value.length === 0 || !isSupportedFormat(format)) {
    return null;
  }
  try {
    const hints: Map<EncodeHintType, Object> = new Map();
    hints.set(EncodeHintType.MARGIN, 0);
    if (format === 'AZTEC' || format === 'QR_CODE' || format === 'PDF_417' || format === 'DATA_MATRIX') {
      hints.set(EncodeHintType.CHARACTER_SET, 'UTF-8');
    }
    // Asked for 1x1 (0 is refused), every writer gives its natural size: one pixel a module; renderBarcode scales it.
    return new MultiFormatWriter().encode(value, zxingFormat(format), 1, 1, hints);
  } catch (e) {
    hilog.debug(0x0001, 'Barcode', '%{public}s cannot carry the value: %{public}s', format, errText(e));
    return null;
  }
}

export function isValidFor(value: string, format: string): boolean {
  return encodeMatrix(value, format) !== null;
}

/**
 * The barcode as a black-on-white PixelMap, each module `scale` pixels wide; a 1D code is `barHeight`
 * modules tall. Null when the value cannot be carried by that format.
 */
export function renderBarcode(value: string, format: string, scale: number = 4, barHeight: number = 40): image.PixelMap | null {
  const m = encodeMatrix(value, format);
  if (m === null) {
    return null;
  }
  const mw = m.getWidth();
  const oneD = isOneDimensional(format);
  const mh = oneD ? barHeight : m.getHeight();
  const width = mw * scale;
  const height = mh * scale;
  if (width <= 0 || height <= 0) {
    return null;
  }
  const buf = new ArrayBuffer(width * height * 4);
  const px = new Uint32Array(buf);
  const black = 0xFF000000;
  const white = 0xFFFFFFFF;
  for (let y = 0; y < height; y++) {
    const my = oneD ? 0 : Math.floor(y / scale);
    const row = y * width;
    for (let x = 0; x < width; x++) {
      px[row + x] = m.get(Math.floor(x / scale), my) ? black : white;
    }
  }
  try {
    return image.createPixelMapSync(buf, {
      size: { width: width, height: height },
      pixelFormat: image.PixelMapFormat.BGRA_8888,
      editable: false,
      alphaType: image.AlphaType.OPAQUE
    });
  } catch (e) {
    return null;
  }
}
