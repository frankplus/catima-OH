// Where a card's pictures live, named as Catima names them (Utils.getCardImageFileName), so a backup maps
// onto them file for file: `<filesDir>/card_<cardId>_<front|back|icon>.png`.
//
// Store PNG bytes (image.ImagePacker with format 'image/png'): exports copy the files as they are, under
// these names, and Catima reads them as PNG. 'icon' is the card's thumbnail.
// Usage:
//   saveCardImage(ctx, card.id, ImageLocationType.front, pngBytes);   // null bytes delete the picture
//   Image(hasCardImage(ctx, id, ImageLocationType.front) ? 'file://' + cardImagePath(ctx, id, ...) : ...)
//   deleteCardImages(ctx, id);                                         // when the card is deleted
// All functions are synchronous and throw the file system's error when a write fails.
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errText } from '../common/Log';
import { readAllFd, writeAllFd } from './importexport/FileBytes';

const TAG = 'CardImages';

export enum ImageLocationType {
  front = 'front',
  back = 'back',
  icon = 'icon'
}

/** Catima's order of the image types (ImageLocationType.values()). */
export const IMAGE_LOCATION_TYPES: ImageLocationType[] =
  [ImageLocationType.front, ImageLocationType.back, ImageLocationType.icon];

/** Utils.CARD_IMAGE_FILENAME_REGEX: groups 1 'card_', 2 the card id, 3 '_<type>.png'. */
export const CARD_IMAGE_FILENAME_REGEX: RegExp = new RegExp('^(card_)(\\d+)(_(?:front|back|icon)\\.png)$');

/** Utils.getCardImageFileName. */
export function cardImageFileName(cardId: number, type: ImageLocationType): string {
  return `card_${cardId}_${type}.png`;
}

/** The absolute path of a file kept beside the card images. */
export function imageFilePath(ctx: common.Context, fileName: string): string {
  return `${ctx.filesDir}/${fileName}`;
}

export function cardImagePath(ctx: common.Context, cardId: number, type: ImageLocationType): string {
  return imageFilePath(ctx, cardImageFileName(cardId, type));
}

export function hasCardImage(ctx: common.Context, cardId: number, type: ImageLocationType): boolean {
  return fs.accessSync(cardImagePath(ctx, cardId, type));
}

/** The image types this card has a picture for, in Catima's order. */
export function existingCardImages(ctx: common.Context, cardId: number): ImageLocationType[] {
  return IMAGE_LOCATION_TYPES.filter((t: ImageLocationType) => hasCardImage(ctx, cardId, t));
}

/** The bytes of a file of the images folder, or null when it does not exist. */
export function readImageFile(ctx: common.Context, fileName: string): Uint8Array | null {
  const path = imageFilePath(ctx, fileName);
  if (!fs.accessSync(path)) {
    return null;
  }
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    return readAllFd(file.fd);
  } finally {
    fs.closeSync(file);
  }
}

/** Writes (or, with null, deletes) a file of the images folder, as Utils.saveCardImage. */
export function writeImageFile(ctx: common.Context, fileName: string, bytes: Uint8Array | null): void {
  const path = imageFilePath(ctx, fileName);
  if (bytes === null) {
    if (fs.accessSync(path)) {
      fs.unlinkSync(path);
    }
    return;
  }
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    writeAllFd(file.fd, bytes);
  } catch (e) {
    hilog.error(0x0001, TAG, 'write %{public}s failed: %{public}s', fileName, errText(e));
    throw e as Error;
  } finally {
    fs.closeSync(file);
  }
}

export function readCardImage(ctx: common.Context, cardId: number, type: ImageLocationType): Uint8Array | null {
  return readImageFile(ctx, cardImageFileName(cardId, type));
}

/** Saves the card's picture of this type (PNG bytes); null deletes it. */
export function saveCardImage(ctx: common.Context, cardId: number, type: ImageLocationType,
  png: Uint8Array | null): void {
  writeImageFile(ctx, cardImageFileName(cardId, type), png);
}

/** Deletes every picture of the card. */
export function deleteCardImages(ctx: common.Context, cardId: number): void {
  for (const t of IMAGE_LOCATION_TYPES) {
    saveCardImage(ctx, cardId, t, null);
  }
}
