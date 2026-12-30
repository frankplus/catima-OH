// Pictures of a card in memory: decoding a picked or captured image into a PixelMap no larger than Catima keeps
// (Utils.resizeBitmap with BITMAP_SIZE_BIG for the front and back, BITMAP_SIZE_SMALL for the thumbnail), packing
// one into the PNG bytes model/CardImages stores, loading a stored one, and the header colour a thumbnail gives.
// Every function rejects or throws with the system's error; the screens catch, log and show a toast.
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { cardImagePath, hasCardImage, ImageLocationType } from '../model/CardImages';

/** Utils.BITMAP_SIZE_SMALL: the longest side of a thumbnail. */
export const BITMAP_SIZE_SMALL: number = 512;
/** Utils.BITMAP_SIZE_BIG: the longest side of a front or back picture. */
export const BITMAP_SIZE_BIG: number = 1600;

/** The longest side Catima keeps for a picture of this type. */
export function maxSizeFor(type: ImageLocationType): number {
  return type === ImageLocationType.icon ? BITMAP_SIZE_SMALL : BITMAP_SIZE_BIG;
}

/** Utils.resizeBitmap's target size: the same picture when it fits, else scaled so the longest side is maxSize. */
function fitSize(width: number, height: number, maxSize: number): image.Size {
  if (Math.max(width, height) <= maxSize) {
    return { width: width, height: height };
  }
  if (height > width) {
    return { width: Math.max(1, Math.round(width / (height / maxSize))), height: maxSize };
  }
  if (width > height) {
    return { width: maxSize, height: Math.max(1, Math.round(height / (width / maxSize))) };
  }
  return { width: maxSize, height: maxSize };
}

async function decodeSource(source: image.ImageSource, maxSize: number): Promise<image.PixelMap> {
  try {
    const info = await source.getImageInfo();
    const opts: image.DecodingOptions = {
      desiredSize: fitSize(info.size.width, info.size.height, maxSize),
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    };
    return await source.createPixelMap(opts);
  } finally {
    await source.release();
  }
}

/** Decodes an image file (a picker's media URI, or a path in the sandbox) downscaled to maxSize. */
export async function decodeImageUri(uri: string, maxSize: number): Promise<image.PixelMap> {
  const file: fs.File = await fs.open(uri, fs.OpenMode.READ_ONLY);
  try {
    return await decodeSource(image.createImageSource(file.fd), maxSize);
  } finally {
    await fs.close(file);
  }
}

/** Packs a picture as PNG, as Catima stores card images. */
export async function encodePng(pm: image.PixelMap): Promise<Uint8Array> {
  const packer = image.createImagePacker();
  try {
    const opts: image.PackingOption = { format: 'image/png', quality: 100 };
    const data = await packer.packToData(pm, opts);
    return new Uint8Array(data);
  } finally {
    await packer.release();
  }
}

/** A downscaled copy of a picture (the thumbnail made from the front or back picture). */
export async function resizedCopy(pm: image.PixelMap, maxSize: number): Promise<image.PixelMap> {
  const png = await encodePng(pm);
  return decodeSource(image.createImageSource(png.buffer as ArrayBuffer), maxSize);
}

/** The stored picture of the card, or null when it has none. */
export async function loadCardImage(ctx: common.Context, cardId: number,
  type: ImageLocationType): Promise<image.PixelMap | null> {
  if (cardId < 0 || !hasCardImage(ctx, cardId, type)) {
    return null;
  }
  return decodeImageUri(cardImagePath(ctx, cardId, type), Number.MAX_SAFE_INTEGER);
}

/** The card's thumbnail for an Image component ('file://…'), or '' when it has none. */
export function cardIconUri(ctx: common.Context, cardId: number): string {
  return hasCardImage(ctx, cardId, ImageLocationType.icon) ? `file://${cardImagePath(ctx, cardId, ImageLocationType.icon)}` : '';
}

/**
 * The colour most of the picture is in, as Utils.getHeaderColorFromImage takes the dominant colour of the
 * thumbnail: opaque pixels counted in 4096 boxes of colour, the fullest box's average.
 */
export async function dominantColor(pm: image.PixelMap): Promise<number> {
  const small = await resizedCopy(pm, 64);
  try {
    const info = await small.getImageInfo();
    const stride = small.getBytesNumberPerRow();
    const buf = new ArrayBuffer(small.getPixelBytesNumber());
    await small.readPixelsToBuffer(buf);
    const px = new Uint8Array(buf);
    const count = new Array<number>(4096).fill(0);
    const sumR = new Array<number>(4096).fill(0);
    const sumG = new Array<number>(4096).fill(0);
    const sumB = new Array<number>(4096).fill(0);
    for (let y = 0; y < info.size.height; y++) {
      for (let x = 0; x < info.size.width; x++) {
        const o = y * stride + x * 4;
        if (o + 3 >= px.length || px[o + 3] < 128) {
          continue;
        }
        const r = px[o];
        const g = px[o + 1];
        const b = px[o + 2];
        const box = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
        count[box]++;
        sumR[box] += r;
        sumG[box] += g;
        sumB[box] += b;
      }
    }
    let best = 0;
    for (let i = 1; i < 4096; i++) {
      if (count[i] > count[best]) {
        best = i;
      }
    }
    const n = Math.max(1, count[best]);
    const r = Math.round(sumR[best] / n);
    const g = Math.round(sumG[best] / n);
    const b = Math.round(sumB[best] / n);
    return (0xFF000000 | (r << 16) | (g << 8) | b) >>> 0;
  } finally {
    await small.release();
  }
}

/**
 * Utils.getRecommendedScaleTypeForThumbnailImage: a thumbnail close to a card's 85.6:53.98 shape fills the tile
 * (cropped), any other is fitted whole.
 */
export function thumbnailFit(pm: image.PixelMap | null): ImageFit {
  if (pm === null) {
    return ImageFit.Contain;
  }
  const size = pm.getImageInfoSync().size;
  const ratio = size.width / Math.max(1, size.height);
  return ratio >= 1.55 && ratio <= 1.60 ? ImageFit.Cover : ImageFit.Contain;
}
