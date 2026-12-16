// What the editor offers for a picture (LoyaltyCardEditActivity.ChooseCardImage): for the front and the back,
// Remove image (when there is one), Take a photo and Select an image from gallery; for the thumbnail, Select
// color, Take a photo, Select an image from gallery, then Use front image / Use back image when they are set.
// The picture is downscaled as Catima's resizeBitmap would after its cropper (this port has no cropper).
import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ListRow } from '../../kit/Kit';
import { ImageLocationType } from '../../model/CardImages';
import { BITMAP_SIZE_SMALL, decodeImageUri, dominantColor, maxSizeFor, resizedCopy } from '../../common/CardImageIO';
import { errText } from '../../common/Log';
import { EditDraft } from './EditDraft';

const TAG = 'CardEdit';
/** Utils.createTempFile(TEMP_CAMERA_IMAGE_NAME): where the camera writes the photo. */
const TEMP_CAMERA_IMAGE_NAME = 'LoyaltyCardEditActivity_camera_image.jpg';

export enum ImageAction {
  remove = 'remove',
  selectColor = 'select_color',
  takePhoto = 'take_photo',
  gallery = 'from_gallery',
  useFront = 'use_front',
  useBack = 'use_back'
}

/** The options of the dialog for this picture, in Catima's order. */
export function imageActions(draft: EditDraft, target: ImageLocationType): ImageAction[] {
  const out: ImageAction[] = [];
  if (target === ImageLocationType.icon) {
    out.push(ImageAction.selectColor);
  } else if (draft.imageOf(target) !== null) {
    out.push(ImageAction.remove);
  }
  out.push(ImageAction.takePhoto, ImageAction.gallery);
  if (target === ImageLocationType.icon) {
    if (draft.front !== null) {
      out.push(ImageAction.useFront);
    }
    if (draft.back !== null) {
      out.push(ImageAction.useBack);
    }
  }
  return out;
}

/** The dialog's title for this picture. */
export function imageDialogTitle(target: ImageLocationType): Resource {
  if (target === ImageLocationType.front) {
    return $r('app.string.setFrontImage');
  }
  return target === ImageLocationType.back ? $r('app.string.setBackImage') : $r('app.string.setIcon');
}

function actionLabel(a: ImageAction): Resource {
  switch (a) {
    case ImageAction.remove:
      return $r('app.string.removeImage');
    case ImageAction.selectColor:
      return $r('app.string.selectColor');
    case ImageAction.takePhoto:
      return $r('app.string.takePhoto');
    case ImageAction.gallery:
      return $r('app.string.addFromImage');
    case ImageAction.useFront:
      return $r('app.string.useFrontImage');
    default:
      return $r('app.string.useBackImage');
  }
}

/** The options as rows: each row's id is `image_<action>` (image_remove, image_take_photo, ...). */
@ComponentV2
export struct ImageActionList {
  @Param actions: ImageAction[] = [];
  @Event onAction: (a: ImageAction) => void = () => {};

  build() {
    Column() {
      ForEach(this.actions, (a: ImageAction) => {
        ListRow({ title: actionLabel(a), eid: `image_${a}`, onTap: () => { this.onAction(a); } })
      }, (a: ImageAction) => a)
    }
    .width('100%')
  }
}

/** Gets pictures from the camera and the gallery and puts them into the draft. */
export class ImagePicking {
  private ui: UIContext;
  private ctx: common.UIAbilityContext;

  constructor(ui: UIContext, ctx: common.UIAbilityContext) {
    this.ui = ui;
    this.ctx = ctx;
  }

  private toast(msg: Resource): void {
    this.ui.getPromptAction().showToast({ message: msg });
  }

  /** Thumbnail from the front or back picture (setThumbnailImage(resizeBitmap(..., BITMAP_SIZE_SMALL))). */
  async useAsIcon(draft: EditDraft, source: image.PixelMap): Promise<void> {
    try {
      await this.setPicture(draft, ImageLocationType.icon, await resizedCopy(source, BITMAP_SIZE_SMALL));
    } catch (e) {
      hilog.error(0x0001, TAG, 'thumbnail failed: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingImage'));
    }
  }

  async fromGallery(draft: EditDraft, target: ImageLocationType): Promise<void> {
    let uri = '';
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const sel = await picker.select({ MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1 });
      if (sel.photoUris.length === 0) {
        return;
      }
      uri = sel.photoUris[0];
    } catch (e) {
      hilog.error(0x0001, TAG, 'photo picker failed: %{public}s', errText(e));
      this.toast($r('app.string.failedLaunchingPhotoPicker'));
      return;
    }
    await this.load(draft, target, uri);
  }

  async fromCamera(draft: EditDraft, target: ImageLocationType): Promise<void> {
    const path = `${this.ctx.cacheDir}/${TEMP_CAMERA_IMAGE_NAME}`;
    let uri = '';
    try {
      fs.closeSync(fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC));
      const profile = new cameraPicker.PickerProfile();
      profile.cameraPosition = camera.CameraPosition.CAMERA_POSITION_BACK;
      profile.saveUri = fileUri.getUriFromPath(path);
      const result = await cameraPicker.pick(this.ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
      if (result.resultCode !== 0) {
        return;
      }
      uri = result.resultUri.length > 0 ? result.resultUri : path;
    } catch (e) {
      hilog.error(0x0001, TAG, 'camera failed: %{public}s', errText(e));
      this.toast($r('app.string.cameraPermissionDeniedTitle'));
      return;
    }
    await this.load(draft, target, uri);
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (e) {
      hilog.warn(0x0001, TAG, 'temp photo not removed: %{public}s', errText(e));
    }
  }

  /**
   * Reads an image file (a picked URI or a path) into the draft. recolour: false keeps the header colour (a
   * picture that comes with a card already carrying its colour).
   */
  async load(draft: EditDraft, target: ImageLocationType, uri: string, recolour: boolean = true): Promise<void> {
    try {
      const pm = await decodeImageUri(uri, maxSizeFor(target));
      if (recolour) {
        await this.setPicture(draft, target, pm);
      } else {
        draft.setImage(target, pm);
      }
    } catch (e) {
      hilog.error(0x0001, TAG, 'image read failed: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingImage'));
    }
  }

  /** As Catima: a new thumbnail sets the header colour to the picture's dominant colour. */
  private async setPicture(draft: EditDraft, target: ImageLocationType, pm: image.PixelMap): Promise<void> {
    if (target === ImageLocationType.icon) {
      draft.headerColor = await dominantColor(pm);
    }
    draft.setImage(target, pm);
  }
}
