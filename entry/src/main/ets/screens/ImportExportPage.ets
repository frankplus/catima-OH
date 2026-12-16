// Screen "ImportExport": Backing up and restoring: export writes every card, group and image to a Catima zip (with an optional password) at a place the user picks; import reads a Catima, Fidme or Voucher Vault export back in.
// Keep the root id 'page_ImportExport', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { picker, fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Space, Type } from '../theme/Theme';
import { AppBar, ConfirmDialog, ContentDialog, ListRow, PrimaryButton, TextField } from '../kit/Kit';
import { hostContext } from '../common/CardFormat';
import { errText } from '../common/Log';
import { DataFormat, exportTo, ImportError, importFrom } from '../model/importexport/ImportExport';

/** Catima's import choices, in its order; Loyalty Card Keychain backups are read as Catima's. */
const IMPORT_TITLES: Resource[] = [
  $r('app.string.importCatima'), $r('app.string.importFidme'), $r('app.string.importLoyaltyCardKeychain'),
  $r('app.string.importVoucherVault')
];
const IMPORT_MESSAGES: Resource[] = [
  $r('app.string.importCatimaMessage'), $r('app.string.importFidmeMessage'),
  $r('app.string.importLoyaltyCardKeychainMessage'), $r('app.string.importVoucherVaultMessage')
];
const IMPORT_FORMATS: DataFormat[] = [DataFormat.Catima, DataFormat.Fidme, DataFormat.Catima, DataFormat.VoucherVault];
const IMPORT_NAMES: string[] = ['Catima', 'Fidme', '', 'Voucher Vault'];

/** The dialog open on the screen. */
enum Step { None, ExportPassword, ChooseType, ImportExplain, ImportPassword, Result }

@ComponentV2
export struct ImportExportPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local step: Step = Step.None;
  @Local password: string = '';
  @Local busy: boolean = false;
  @Local importType: number = 0;
  @Local resultTitle: ResourceStr = '';
  @Local resultMessage: string = '';
  /** The file chosen for import, kept while its password is asked for. */
  private importUri: string = '';

  private ctx(): common.UIAbilityContext {
    return hostContext(this.getUIContext()) as common.UIAbilityContext;
  }

  private str(name: string): string {
    return this.ctx().resourceManager.getStringByNameSync(name);
  }

  private exportFileName(): string {
    const d = new Date();
    const pad = (n: number): string => (n < 10 ? '0' : '') + n;
    return `catima_${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}.zip`;
  }

  private showResult(title: string, message: string, error: string): void {
    this.resultTitle = this.str(title);
    this.resultMessage = error.length > 0 ? `${this.str(message)}\n\n${this.str('include_if_asking_support')}\n\n${error}` :
      this.str(message);
    this.step = Step.Result;
  }

  private async doExport(): Promise<void> {
    const password = this.password;
    this.step = Step.None;
    let uris: string[] = [];
    try {
      const saver = new picker.DocumentViewPicker(this.ctx());
      uris = await saver.save({ newFileNames: [this.exportFileName()] });
    } catch (e) {
      hilog.error(0x0001, 'ImportExport', 'picker: %{public}s', errText(e));
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.failedOpeningFileManager') });
      return;
    }
    if (uris.length === 0) {
      return;
    }
    this.busy = true;
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      await exportTo(this.ctx(), file.fd, password);
      this.showResult('exportSuccessfulTitle', 'exportSuccessful', '');
    } catch (e) {
      hilog.error(0x0001, 'ImportExport', 'export: %{public}s', errText(e));
      this.showResult('exportFailedTitle', 'exportFailed', errText(e));
    } finally {
      if (file !== null) {
        fileIo.closeSync(file);
      }
      this.busy = false;
    }
  }

  private async pickImportFile(): Promise<void> {
    this.step = Step.None;
    try {
      const chooser = new picker.DocumentViewPicker(this.ctx());
      const uris = await chooser.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      this.importUri = uris[0];
      this.password = '';
      await this.doImport();
    } catch (e) {
      hilog.error(0x0001, 'ImportExport', 'picker: %{public}s', errText(e));
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.failedOpeningFileManager') });
    }
  }

  private async doImport(): Promise<void> {
    this.step = Step.None;
    this.busy = true;
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(this.importUri, fileIo.OpenMode.READ_ONLY);
      await importFrom(this.ctx(), file.fd, IMPORT_FORMATS[this.importType], this.password);
      this.showResult('importSuccessfulTitle', 'importSuccessful', '');
    } catch (e) {
      const kind = e instanceof ImportError ? (e as ImportError).kind : 'io';
      if (kind === 'password' || kind === 'badPassword') {
        if (kind === 'badPassword') {
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.passwordRequired') });
        }
        this.password = '';
        this.step = Step.ImportPassword;
      } else {
        hilog.error(0x0001, 'ImportExport', 'import: %{public}s', errText(e));
        this.showResult('importFailedTitle', 'importFailed', errText(e));
      }
    } finally {
      if (file !== null) {
        fileIo.closeSync(file);
      }
      this.busy = false;
    }
  }

  @Builder
  passwordContent() {
    TextField({
      text: this.password, placeholder: $r('app.string.exportPasswordHint'), eid: 'password_input', inputType: InputType.Password,
      onChange: (v: string) => { this.password = v; }
    })
  }

  @Builder
  typeContent() {
    Column() {
      ForEach(IMPORT_TITLES, (t: Resource, i: number) => {
        ListRow({
          title: IMPORT_NAMES[i].length > 0 ? IMPORT_NAMES[i] : $r('app.string.app_loyalty_card_keychain'),
          eid: `import_type_${i}`,
          onTap: () => {
            this.importType = i;
            this.step = Step.ImportExplain;
          }
        })
      }, (t: Resource, i: number) => `${i}`)
    }
  }

  @Builder
  section(title: ResourceStr, explanation: ResourceStr) {
    Divider().color(AppColors.divider)
    Text(title)
      .fontSize(Type.subtitle)
      .fontColor(AppColors.textPrimary)
      .margin({ top: Space.m })
    Text(explanation)
      .fontSize(Type.body)
      .fontColor(AppColors.textSecondary)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({ title: $r('app.string.importExport'), onBack: () => { this.pathStack.pop(); } })
          Scroll() {
            Column({ space: Space.m }) {
              Text($r('app.string.importExportHelp'))
                .fontSize(Type.body)
                .fontColor(AppColors.textPrimary)
              this.section($r('app.string.exportName'), $r('app.string.exportOptionExplanation'))
              PrimaryButton({ label: $r('app.string.exportName'), eid: 'export_button', busy: this.busy, onTap: () => {
                this.password = '';
                this.step = Step.ExportPassword;
              } })
              this.section($r('app.string.importOptionFilesystemTitle'), $r('app.string.importOptionFilesystemExplanation'))
              PrimaryButton({ label: $r('app.string.importOptionFilesystemButton'), eid: 'import_button', busy: this.busy,
                onTap: () => { this.step = Step.ChooseType; } })
            }
            .alignItems(HorizontalAlign.Start)
            .padding({ left: Space.l, right: Space.l, top: Space.s, bottom: Space.xl })
          }
          .layoutWeight(1)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')

        ContentDialog({
          shown: this.step === Step.ExportPassword || this.step === Step.ImportPassword,
          title: this.step === Step.ExportPassword ? $r('app.string.exportPassword') : $r('app.string.passwordRequired'),
          confirmLabel: $r('app.string.ok'),
          eid: 'password_dialog',
          onConfirm: () => {
            if (this.step === Step.ExportPassword) {
              this.doExport();
            } else {
              this.doImport();
            }
          },
          onClose: () => { this.step = Step.None; },
          content: () => { this.passwordContent(); }
        })
        ContentDialog({
          shown: this.step === Step.ChooseType,
          title: $r('app.string.chooseImportType'),
          eid: 'import_type_dialog',
          onClose: () => { this.step = Step.None; },
          content: () => { this.typeContent(); }
        })
        ConfirmDialog({
          shown: this.step === Step.ImportExplain,
          title: IMPORT_TITLES[this.importType],
          message: IMPORT_MESSAGES[this.importType],
          confirmLabel: $r('app.string.ok'),
          cancelLabel: $r('app.string.cancel'),
          onConfirm: () => { this.pickImportFile(); },
          onCancel: () => { this.step = Step.None; }
        })
        ConfirmDialog({
          shown: this.step === Step.Result,
          title: this.resultTitle,
          message: this.resultMessage,
          confirmLabel: $r('app.string.ok'),
          showCancel: false,
          onConfirm: () => { this.step = Step.None; },
          onCancel: () => { this.step = Step.None; }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_ImportExport')
  }
}
