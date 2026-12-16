// Screen "Scan": The camera looks for a barcode and opens the editor with what it read. 'More options' offers the other ways to add a card: without a barcode, by entering the barcode by hand, from an image in the gallery. Without camera permission it says so and leads to the settings.
// Keep the root id 'page_Scan', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Size, Space, Type } from '../theme/Theme';
import { AppBar, ConfirmDialog, ContentDialog, Fab, IconButton, Icons, ListRow, PrimaryButton, TextField } from '../kit/Kit';
import { hostContext } from '../common/CardFormat';
import { openNewCard } from '../common/Nav';
import { loadPassResults, openPassResult, PassChooser } from '../common/PkpassOpen';
import { PassResult } from '../model/Pkpass';
import { CameraScanner } from '../model/CameraScanner';
import { DecodedBarcode, decodeImageFile } from '../model/BarcodeDecode';
import { errText } from '../common/Log';

/** What the scanner gives back when the editor asked it for a barcode ("Edit barcode"). */
export interface ScanResult {
  cardId: string;
  barcodeType: string;
}

const CAMERA: Permissions = 'ohos.permission.CAMERA';

@ComponentV2
export struct ScanPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local routeParam: string = '';
  @Local cameraState: string = 'starting';
  @Local torch: boolean = false;
  @Local torchSupported: boolean = false;
  @Local optionsShown: boolean = false;
  @Local noBarcodeShown: boolean = false;
  @Local manualWarningShown: boolean = false;
  @Local noBarcodeId: string = '';
  @Local noBarcodeError: boolean = false;
  @Local passResults: PassResult[] = [];
  @Local aspect: number = 9 / 16;
  private scanner: CameraScanner = new CameraScanner();
  private xc: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private visible: boolean = false;
  private done: boolean = false;
  private started: boolean = false;

  private returning(): boolean {
    return this.routeParam === 'return';
  }

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  /** Whether the camera may be used already, without asking (asked and allowed before). */
  private granted(): boolean {
    const ctx = hostContext(this.getUIContext());
    const atm = abilityAccessCtrl.createAtManager();
    try {
      return atm.checkAccessTokenSync(ctx.applicationInfo.accessTokenId, CAMERA) ===
        abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      hilog.error(0x0001, 'Scan', 'permission check: %{public}s', errText(e));
      return false;
    }
  }

  /** The system's question, asked when the user taps to allow the camera; refused for good, the settings. */
  private async requestCamera(): Promise<void> {
    const ctx = hostContext(this.getUIContext());
    const atm = abilityAccessCtrl.createAtManager();
    try {
      const r = await atm.requestPermissionsFromUser(ctx, [CAMERA]);
      if (r.authResults[0] === 0) {
        this.surfaceId = '';
        this.cameraState = 'starting';
      } else {
        this.cameraState = 'denied';
      }
    } catch (e) {
      hilog.error(0x0001, 'Scan', 'permission: %{public}s', errText(e));
      this.cameraState = 'denied';
    }
  }

  private async startCamera(): Promise<void> {
    if (!this.visible || this.done || this.started) {
      return;
    }
    if (!this.granted()) {
      if (this.cameraState !== 'denied') {
        this.cameraState = 'ask';
      }
      return;
    }
    if (this.surfaceId.length === 0) {
      return;
    }
    this.started = true;
    try {
      await this.scanner.start(hostContext(this.getUIContext()), this.surfaceId, (b: DecodedBarcode) => {
        this.found(b.text, b.format);
      });
      this.torchSupported = this.scanner.isTorchSupported();
      this.cameraState = 'running';
    } catch (e) {
      hilog.error(0x0001, 'Scan', 'camera: %{public}s', errText(e));
      this.cameraState = 'failed';
      this.started = false;
    }
  }

  private async stopCamera(): Promise<void> {
    this.torch = false;
    if (this.started) {
      this.started = false;
      await this.scanner.stop();
    }
  }

  /** A barcode was read (or a card ID typed): hand it to the editor. */
  private found(cardId: string, barcodeType: string): void {
    if (this.done) {
      return;
    }
    this.done = true;
    this.stopCamera();
    if (this.returning()) {
      const r: ScanResult = { cardId: cardId, barcodeType: barcodeType };
      this.pathStack.pop(r);
    } else {
      openNewCard(this.pathStack, cardId, barcodeType);
    }
  }

  private async fromImage(): Promise<void> {
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const sel = await picker.select({ MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1 });
      if (sel.photoUris.length === 0) {
        return;
      }
      const file = fileIo.openSync(sel.photoUris[0], fileIo.OpenMode.READ_ONLY);
      try {
        const b = await decodeImageFile(file.fd);
        if (b === null) {
          this.toast($r('app.string.noBarcodeFound'));
        } else {
          this.found(b.text, b.format);
        }
      } finally {
        fileIo.closeSync(file);
      }
    } catch (e) {
      hilog.error(0x0001, 'Scan', 'image: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingFile'));
    }
  }

  private async fromPassFile(): Promise<void> {
    try {
      const chooser = new picker.DocumentViewPicker(hostContext(this.getUIContext()));
      const uris = await chooser.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const results = await loadPassResults(this.getUIContext(), uris[0]);
      if (results.length === 1) {
        this.usePass(results[0]);
      } else {
        this.passResults = results;
      }
    } catch (e) {
      hilog.error(0x0001, 'Scan', 'pass file: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingFile'));
    }
  }

  /** A card read from a pass: the editor opens with all of it (or, asked for a barcode, its barcode). */
  private usePass(r: PassResult): void {
    this.passResults = [];
    if (this.returning()) {
      this.found(r.card.barcodeId ?? r.card.cardId, r.card.barcodeType ?? '');
      return;
    }
    this.done = true;
    this.stopCamera();
    openPassResult(this.getUIContext(), this.pathStack, r, true);
  }

  private openSelector(): void {
    this.pathStack.pushPathByName('BarcodeSelector', this.returning() ? 'return' : '', (info: PopInfo) => {
      const r = info.result as ScanResult;
      if (r !== undefined && r !== null) {
        // Not from inside the pop that is running: hand the result on once it has finished.
        setTimeout(() => { this.found(r.cardId, r.barcodeType); }, 0);
      }
    });
  }


  private openAppSettings(): void {
    const ctx = hostContext(this.getUIContext());
    ctx.startAbility({
      bundleName: 'com.ohos.settings',
      abilityName: 'com.ohos.settings.MainAbility',
      uri: 'application_info_entry',
      parameters: { pushParams: ctx.abilityInfo.bundleName }
    }).catch((e: Error) => {
      hilog.error(0x0001, 'Scan', 'settings: %{public}s', errText(e));
    });
  }

  @Builder
  barActions() {
    if (this.torchSupported && this.cameraState === 'running') {
      IconButton({
        symbol: this.torch ? Icons.lightMode : Icons.energy,
        label: this.torch ? $r('app.string.turn_flashlight_off') : $r('app.string.turn_flashlight_on'),
        eid: 'flashlight_toggle',
        onTap: () => {
          this.torch = !this.torch;
          this.scanner.setTorch(this.torch);
        }
      })
    }
  }

  @Builder
  cameraError() {
    Column({ space: Space.l }) {
      Image($r('app.media.camera_error'))
        .width(96)
        .height(96)
        .fillColor(AppColors.danger)
      Text(this.cameraState === 'ask' ? $r('app.string.cameraPermissionRequired') :
        $r('app.string.cameraPermissionDeniedTitle'))
        .fontSize(Type.display)
        .fontColor(AppColors.textPrimary)
        .textAlign(TextAlign.Center)
      Text(this.cameraState === 'denied' ? $r('app.string.noCameraPermissionDirectToSystemSetting') :
        $r('app.string.port_camera_failed'))
        .id('camera_error')
        .fontSize(Type.body)
        .fontColor(AppColors.textSecondary)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          if (this.cameraState === 'denied') {
            this.openAppSettings();
          }
        })
        .visibility(this.cameraState === 'ask' ? Visibility.None : Visibility.Visible)
      if (this.cameraState === 'ask') {
        PrimaryButton({ label: $r('app.string.port_allow_camera'), eid: 'grant_camera', fill: false, onTap: () => {
          this.requestCamera();
        } })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding(Space.xl)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  preview() {
    Stack() {
      XComponent({ type: XComponentType.SURFACE, controller: this.xc })
        .id('camera_preview')
        .width('100%')
        .aspectRatio(this.aspect)
        .onLoad(() => {
          this.surfaceId = this.xc.getXComponentSurfaceId();
          const profile = this.scanner.chooseProfile(hostContext(this.getUIContext()));
          if (profile !== null) {
            this.xc.setXComponentSurfaceRect({ surfaceWidth: profile.size.height, surfaceHeight: profile.size.width });
            this.aspect = profile.size.height / profile.size.width;
          }
          this.startCamera();
        })
      Column()
        .width('70%')
        .aspectRatio(1.6)
        .border({ width: 2, color: $r('app.color.scan_frame'), radius: Space.s })
    }
    .width('100%')
    .layoutWeight(1)
    .clip(true)
    .backgroundColor($r('app.color.scan_background'))
  }

  @Builder
  optionsContent() {
    Column() {
      ListRow({ title: $r('app.string.addWithoutBarcode'), eid: 'add_without_barcode', onTap: () => {
        this.optionsShown = false;
        this.noBarcodeId = '';
        this.noBarcodeError = false;
        this.noBarcodeShown = true;
      } })
      ListRow({ title: $r('app.string.addManually'), eid: 'add_manually', onTap: () => {
        this.optionsShown = false;
        this.manualWarningShown = true;
      } })
      ListRow({ title: $r('app.string.addFromImage'), eid: 'add_from_image', onTap: () => {
        this.optionsShown = false;
        this.fromImage();
      } })
      ListRow({ title: $r('app.string.addFromPkpass'), eid: 'add_from_pkpass', onTap: () => {
        this.optionsShown = false;
        this.fromPassFile();
      } })
    }
    .width('100%')
  }

  @Builder
  noBarcodeContent() {
    TextField({
      text: this.noBarcodeId, placeholder: $r('app.string.enter_card_id'), eid: 'no_barcode_card_id',
      error: this.noBarcodeError ? $r('app.string.card_id_must_not_be_empty') : '',
      onChange: (v: string) => {
        this.noBarcodeId = v;
        this.noBarcodeError = false;
      }
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({
            title: $r('app.string.scanCardBarcode'),
            onBack: () => { this.pathStack.pop(); },
            actions: () => { this.barActions(); }
          })
          if (this.cameraState === 'ask' || this.cameraState === 'denied' || this.cameraState === 'failed') {
            this.cameraError()
          } else {
            this.preview()
          }
        }
        .width('100%')
        .height('100%')

        Fab({ symbol: Icons.more, label: $r('app.string.action_more_options'), eid: 'more_options', onTap: () => {
          this.optionsShown = true;
        } })
        ContentDialog({
          shown: this.optionsShown,
          title: $r('app.string.add_a_card_in_a_different_way'),
          eid: 'more_options_dialog',
          onClose: () => { this.optionsShown = false; },
          content: () => { this.optionsContent(); }
        })
        ContentDialog({
          shown: this.noBarcodeShown,
          title: $r('app.string.addWithoutBarcode'),
          confirmLabel: $r('app.string.ok'),
          eid: 'no_barcode_dialog',
          onConfirm: () => {
            if (this.noBarcodeId.length === 0) {
              this.noBarcodeError = true;
              return;
            }
            this.noBarcodeShown = false;
            this.found(this.noBarcodeId, '');
          },
          onClose: () => { this.noBarcodeShown = false; },
          content: () => { this.noBarcodeContent(); }
        })
        PassChooser({
          results: this.passResults,
          onPick: (r: PassResult) => { this.usePass(r); },
          onClose: () => { this.passResults = []; }
        })
        ConfirmDialog({
          shown: this.manualWarningShown,
          title: $r('app.string.add_manually_warning_title'),
          message: $r('app.string.add_manually_warning_message'),
          confirmLabel: $r('app.string.continue_'),
          cancelLabel: $r('app.string.cancel'),
          onConfirm: () => {
            this.manualWarningShown = false;
            this.openSelector();
          },
          onCancel: () => { this.manualWarningShown = false; }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_Scan')
    .onReady((ctx: NavDestinationContext) => {
      this.routeParam = (ctx.pathInfo.param as string) ?? '';
    })
    .onShown(() => {
      this.visible = true;
      this.startCamera();
    })
    .onHidden(() => {
      this.visible = false;
      this.stopCamera();
    })
  }
}
