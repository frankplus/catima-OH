// The camera behind the scan screen: the back camera's preview on the page's XComponent, and a second
// preview stream into an ImageReceiver whose frames are decoded in the task pool until a barcode is read.
import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DecodedBarcode, decodeInPool } from './BarcodeDecode';
import { errText } from '../common/Log';

const TAG = 'CameraScanner';
const MAX_DECODE_SIDE = 1280;

export class CameraScanner {
  private manager: camera.CameraManager | null = null;
  private input: camera.CameraInput | null = null;
  private session: camera.PhotoSession | null = null;
  private outputs: camera.PreviewOutput[] = [];
  private receiver: image.ImageReceiver | null = null;
  private busy: boolean = false;
  private running: boolean = false;
  private lastDecode: number = 0;
  /** The chosen stream size (landscape, as the sensor gives it). */
  previewWidth: number = 1280;
  previewHeight: number = 720;

  /** The preview size this device offers that the XComponent should be shaped for; null without a back camera. */
  chooseProfile(ctx: common.Context): camera.Profile | null {
    this.manager = camera.getCameraManager(ctx);
    const device = this.backCamera();
    if (device === null) {
      return null;
    }
    const cap = this.manager.getSupportedOutputCapability(device, camera.SceneMode.NORMAL_PHOTO);
    const yuv = cap.previewProfiles.filter((p: camera.Profile) => p.format === camera.CameraFormat.CAMERA_FORMAT_YUV_420_SP);
    const pool = yuv.length > 0 ? yuv : cap.previewProfiles;
    if (pool.length === 0) {
      return null;
    }
    const fitting = pool.filter((p: camera.Profile) => p.size.width <= MAX_DECODE_SIDE && p.size.width >= 640)
      .sort((a: camera.Profile, b: camera.Profile) => b.size.width - a.size.width);
    const chosen = fitting.length > 0 ? fitting[0] : pool[0];
    this.previewWidth = chosen.size.width;
    this.previewHeight = chosen.size.height;
    return chosen;
  }

  private backCamera(): camera.CameraDevice | null {
    const cams = this.manager?.getSupportedCameras() ?? [];
    const back = cams.find((c: camera.CameraDevice) => c.cameraPosition === camera.CameraPosition.CAMERA_POSITION_BACK);
    return back ?? (cams.length > 0 ? cams[0] : null);
  }

  async start(ctx: common.Context, surfaceId: string, onFound: (b: DecodedBarcode) => void): Promise<void> {
    const profile = this.chooseProfile(ctx);
    const device = this.backCamera();
    if (profile === null || device === null || this.manager === null) {
      throw new Error('no camera');
    }
    this.input = this.manager.createCameraInput(device);
    await this.input.open();
    const preview = this.manager.createPreviewOutput(profile, surfaceId);
    this.receiver = image.createImageReceiver(profile.size, image.ImageFormat.JPEG, 4);
    const frames = this.manager.createPreviewOutput(profile, await this.receiver.getReceivingSurfaceId());
    this.outputs = [preview, frames];
    this.session = this.manager.createSession(camera.SceneMode.NORMAL_PHOTO) as camera.PhotoSession;
    this.session.beginConfig();
    this.session.addInput(this.input);
    this.session.addOutput(preview);
    this.session.addOutput(frames);
    await this.session.commitConfig();
    try {
      preview.setPreviewRotation(preview.getPreviewRotation(0), true);
    } catch (e) {
      hilog.warn(0x0001, TAG, 'rotation: %{public}s', errText(e));
    }
    this.running = true;
    this.receiver.on('imageArrival', () => { this.onFrame(onFound); });
    await this.session.start();
    try {
      if (this.session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO)) {
        this.session.setFocusMode(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO);
      }
    } catch (e) {
      hilog.warn(0x0001, TAG, 'focus: %{public}s', errText(e));
    }
  }

  private async onFrame(onFound: (b: DecodedBarcode) => void): Promise<void> {
    const receiver = this.receiver;
    if (receiver === null) {
      return;
    }
    let img: image.Image | null = null;
    try {
      img = await receiver.readLatestImage();
      if (!this.running || this.busy || Date.now() - this.lastDecode < 150) {
        return;
      }
      this.busy = true;
      const comp = await img.getComponent(image.ComponentType.JPEG);
      const w = img.size.width;
      const h = img.size.height;
      const stride = comp.rowStride > 0 ? comp.rowStride : w;
      const src = new Uint8Array(comp.byteBuffer);
      const lum = new Uint8ClampedArray(w * h);
      for (let y = 0; y < h; y++) {
        lum.set(src.subarray(y * stride, y * stride + w), y * w);
      }
      await img.release();
      img = null;
      const found = await decodeInPool(lum, w, h, true);
      this.lastDecode = Date.now();
      if (found !== null && this.running) {
        this.running = false;
        onFound(found);
      }
    } catch (e) {
      hilog.warn(0x0001, TAG, 'frame: %{public}s', errText(e));
    } finally {
      this.busy = false;
      if (img !== null) {
        await img.release();
      }
    }
  }

  isTorchSupported(): boolean {
    try {
      return this.manager?.isTorchSupported() ?? false;
    } catch (e) {
      return false;
    }
  }

  setTorch(on: boolean): void {
    try {
      this.manager?.setTorchMode(on ? camera.TorchMode.ON : camera.TorchMode.OFF);
    } catch (e) {
      hilog.warn(0x0001, TAG, 'torch: %{public}s', errText(e));
    }
  }

  async stop(): Promise<void> {
    this.running = false;
    this.receiver?.off('imageArrival');
    try {
      await this.session?.stop();
      await this.session?.release();
      for (const o of this.outputs) {
        await o.release();
      }
      await this.input?.close();
      await this.receiver?.release();
    } catch (e) {
      hilog.warn(0x0001, TAG, 'stop: %{public}s', errText(e));
    }
    this.session = null;
    this.outputs = [];
    this.input = null;
    this.receiver = null;
  }
}
