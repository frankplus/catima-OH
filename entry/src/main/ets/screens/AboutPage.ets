// Screen "About": Version, credits, licence, the source and privacy policy links, help translate, rate and report an issue, as Catima lists them.
// Keep the root id 'page_About', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { bundleManager, common, Want } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Space, Type } from '../theme/Theme';
import { AppBar, ContentDialog, ListRow } from '../kit/Kit';
import { hostContext } from '../common/CardFormat';
import { errText } from '../common/Log';

const URL_CHANGELOG = 'https://catima.app/changelog/';
const URL_TRANSLATE = 'https://hosted.weblate.org/engage/catima/';
const URL_LICENSE = 'https://github.com/CatimaLoyalty/Android/blob/main/LICENSE';
const URL_SOURCE = 'https://github.com/CatimaLoyalty/Android/';
const URL_PRIVACY = 'https://catima.app/privacy-policy/';
const URL_DONATE = 'https://catima.app/donate';
const URL_ISSUES = 'https://github.com/CatimaLoyalty/Android/issues';

/** The libraries and resources this port is built with, as Catima's credits list its own. */
const LIBRARIES: string = '\n• ZXing for OpenHarmony (https://gitcode.com/openharmony-tpc/zxing) — Apache 2.0';
const RESOURCES: string = '\n• HarmonyOS Symbol icons — Apache 2.0\n• Catima artwork (https://github.com/CatimaLoyalty/Android) — GPLv3+';

/** The dialog open: which text, and whether it has a page online. */
enum Shown { None, Credits, License, Privacy }

@ComponentV2
export struct AboutPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local version: string = '';
  @Local shown: Shown = Shown.None;
  @Local dialogText: string = '';

  aboutToAppear(): void {
    try {
      this.version = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
    } catch (e) {
      hilog.error(0x0001, 'About', 'version: %{public}s', errText(e));
    }
  }

  private ctx(): common.UIAbilityContext {
    return hostContext(this.getUIContext()) as common.UIAbilityContext;
  }

  private str(name: string, arg: string = ''): string {
    return this.ctx().resourceManager.getStringByNameSync(name, arg);
  }

  private raw(file: string): string {
    try {
      const bytes = this.ctx().resourceManager.getRawFileContentSync(file);
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } catch (e) {
      hilog.error(0x0001, 'About', 'read %{public}s: %{public}s', file, errText(e));
      return '';
    }
  }

  private open(url: string): void {
    const want: Want = { action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'], uri: url };
    this.ctx().startAbility(want).catch((e: Error) => {
      hilog.error(0x0001, 'About', 'open %{private}s: %{public}s', url, errText(e));
      this.getUIContext().getPromptAction().showToast({ message: url });
    });
  }

  private show(which: Shown): void {
    if (which === Shown.Credits) {
      const contributors = this.raw('contributors.txt').trim().split('\n').map((l: string) => `\n• ${l}`).join('');
      this.dialogText = `${this.str('app_copyright_old')}\n\n${this.str('app_contributors', contributors)}\n\n` +
        `${this.str('app_libraries', LIBRARIES)}\n\n${this.str('app_resources', RESOURCES)}`;
    } else {
      this.dialogText = this.raw(which === Shown.License ? 'license.txt' : 'privacy.txt');
    }
    this.shown = which;
  }

  private dialogTitle(): Resource {
    return this.shown === Shown.Credits ? $r('app.string.credits') :
      this.shown === Shown.License ? $r('app.string.license') : $r('app.string.privacy_policy');
  }

  @Builder
  dialogContent() {
    Scroll() {
      Text(this.dialogText)
        .id('about_dialog_text')
        .fontSize(Type.secondary)
        .fontColor(AppColors.textPrimary)
        .copyOption(CopyOptions.LocalDevice)
    }
    .constraintSize({ maxHeight: 440 })
    .scrollBar(BarState.Auto)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({ title: this.str('about_title_fmt', this.str('app_name')), onBack: () => { this.pathStack.pop(); } })
          Scroll() {
            Column() {
              ListRow({ title: $r('app.string.version_history'), subtitle: this.str('debug_version_fmt', this.version),
                chevron: true, eid: 'about_version', onTap: () => { this.open(URL_CHANGELOG); } })
              ListRow({ title: $r('app.string.credits'), subtitle: $r('app.string.app_copyright_short'), chevron: true,
                eid: 'about_credits', onTap: () => { this.show(Shown.Credits); } })
              ListRow({ title: $r('app.string.help_translate_this_app'), subtitle: $r('app.string.translate_platform'),
                chevron: true, eid: 'about_translate', onTap: () => { this.open(URL_TRANSLATE); } })
              ListRow({ title: $r('app.string.license'), subtitle: $r('app.string.app_license'), chevron: true,
                eid: 'about_license', onTap: () => { this.show(Shown.License); } })
              ListRow({ title: $r('app.string.source_repository'), subtitle: $r('app.string.on_github'), chevron: true,
                eid: 'about_source', onTap: () => { this.open(URL_SOURCE); } })
              ListRow({ title: $r('app.string.privacy_policy'), subtitle: $r('app.string.and_data_usage'),
                chevron: true, eid: 'about_privacy', onTap: () => { this.show(Shown.Privacy); } })
              ListRow({ title: $r('app.string.donate'), chevron: true, eid: 'about_donate', onTap: () => {
                this.open(URL_DONATE);
              } })
              ListRow({ title: $r('app.string.report_error'), subtitle: $r('app.string.on_github'), chevron: true,
                eid: 'about_report', onTap: () => { this.open(URL_ISSUES); } })
            }
            .padding({ top: Space.s, bottom: Space.xl })
          }
          .layoutWeight(1)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')

        ContentDialog({
          shown: this.shown !== Shown.None,
          title: this.dialogTitle(),
          confirmLabel: this.shown === Shown.Credits ? $r('app.string.ok') : $r('app.string.view_online'),
          showCancel: this.shown !== Shown.Credits,
          cancelLabel: $r('app.string.ok'),
          eid: 'about_dialog',
          onConfirm: () => {
            const which = this.shown;
            this.shown = Shown.None;
            if (which === Shown.License) {
              this.open(URL_LICENSE);
            } else if (which === Shown.Privacy) {
              this.open(URL_PRIVACY);
            }
          },
          onClose: () => { this.shown = Shown.None; },
          content: () => { this.dialogContent(); }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_About')
  }
}
