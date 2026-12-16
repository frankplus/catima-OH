// Screen "Settings": The app's settings as Catima groups them: theme and language; the card list's columns; on a card: volume keys to switch cards, full brightness, keep the screen on.
// Keep the root id 'page_Settings', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { i18n } from '@kit.LocalizationKit';
import { AppColors, Radius, Space } from '../theme/Theme';
import { AppBar, ChoiceRow, ContentDialog, ListRow, SectionHeader, ToggleRow } from '../kit/Kit';
import { hostContext } from '../common/CardFormat';
import { APP_LOCALES, applyLanguage, applyTheme, AppPrefs, ThemeChoice } from '../common/Prefs';

const THEMES: ThemeChoice[] = [ThemeChoice.System, ThemeChoice.Light, ThemeChoice.Dark];
const THEME_LABELS: Resource[] = [
  $r('app.string.settings_system_theme'), $r('app.string.settings_light_theme'), $r('app.string.settings_dark_theme')
];
const PORTRAIT_COLUMNS: number[] = [0, 1, 2, 3, 4];
const LANDSCAPE_COLUMNS: number[] = [0, 3, 4, 5, 6, 7];

/** Which choice the dialog offers. */
enum Choosing { None, Theme, Language, Portrait, Landscape }

@ComponentV2
export struct SettingsPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local theme: ThemeChoice = ThemeChoice.System;
  @Local locale: string = '';
  @Local portrait: number = 0;
  @Local landscape: number = 0;
  @Local volumeKeys: boolean = false;
  @Local maxBright: boolean = true;
  @Local keepOn: boolean = true;
  @Local choosing: Choosing = Choosing.None;

  aboutToAppear(): void {
    const p = this.prefs();
    this.theme = p.theme();
    this.locale = p.locale();
    this.portrait = p.columnsPortrait();
    this.landscape = p.columnsLandscape();
    this.volumeKeys = p.volumeKeysNavigation();
    this.maxBright = p.maxBrightness();
    this.keepOn = p.keepScreenOn();
  }

  private prefs(): AppPrefs {
    return AppPrefs.get(hostContext(this.getUIContext()));
  }

  private str(name: string): string {
    return hostContext(this.getUIContext()).resourceManager.getStringByNameSync(name);
  }

  /** A language in its own words ("Deutsch"), as Catima lists them; '' is the system's. */
  private languageName(tag: string): string {
    if (tag === '') {
      return this.str('settings_system_locale');
    }
    const name = i18n.System.getDisplayLanguage(tag, tag, true);
    return name.length > 0 ? name.charAt(0).toLocaleUpperCase(tag) + name.substring(1) : tag;
  }

  private columnsLabel(n: number): string {
    return n === 0 ? this.str('settings_automatic_column_count') : this.str(`settings_column_count_${n}`);
  }

  private dialogTitle(): Resource {
    switch (this.choosing) {
      case Choosing.Theme:
        return $r('app.string.settings_theme');
      case Choosing.Language:
        return $r('app.string.settings_locale');
      case Choosing.Portrait:
        return $r('app.string.settings_column_count_portrait');
      default:
        return $r('app.string.settings_column_count_landscape');
    }
  }

  private pickTheme(t: ThemeChoice): void {
    this.choosing = Choosing.None;
    this.theme = t;
    this.prefs().setTheme(t);
    applyTheme(hostContext(this.getUIContext()), true);
  }

  private pickLanguage(tag: string): void {
    this.choosing = Choosing.None;
    this.locale = tag;
    applyLanguage(hostContext(this.getUIContext()), tag);
  }

  private pickColumns(n: number): void {
    if (this.choosing === Choosing.Portrait) {
      this.portrait = n;
      this.prefs().setColumnsPortrait(n);
    } else {
      this.landscape = n;
      this.prefs().setColumnsLandscape(n);
    }
    this.choosing = Choosing.None;
  }

  @Builder
  choices() {
    Scroll() {
      Column() {
        if (this.choosing === Choosing.Theme) {
          ForEach(THEMES, (t: ThemeChoice, i: number) => {
            ChoiceRow({ title: THEME_LABELS[i], selected: this.theme === t, eid: `theme_${t}`,
              onTap: () => { this.pickTheme(t); } })
          }, (t: ThemeChoice) => `${t}_${this.theme === t}`)
        } else if (this.choosing === Choosing.Language) {
          ForEach([''].concat(APP_LOCALES), (tag: string) => {
            ChoiceRow({ title: this.languageName(tag), selected: this.locale === tag, eid: `locale_${tag}`,
              onTap: () => { this.pickLanguage(tag); } })
          }, (tag: string) => `${tag}_${this.locale === tag}`)
        } else {
          ForEach(this.choosing === Choosing.Portrait ? PORTRAIT_COLUMNS : LANDSCAPE_COLUMNS, (n: number) => {
            ChoiceRow({
              title: this.columnsLabel(n),
              selected: (this.choosing === Choosing.Portrait ? this.portrait : this.landscape) === n,
              eid: `columns_${n}`, onTap: () => { this.pickColumns(n); }
            })
          }, (n: number) => `${n}_${this.choosing}_${this.portrait}_${this.landscape}`)
        }
      }
    }
    .constraintSize({ maxHeight: 420 })
    .scrollBar(BarState.Auto)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({ title: $r('app.string.settings'), onBack: () => { this.pathStack.pop(); } })
          Scroll() {
            Column({ space: Space.s }) {
              SectionHeader({ title: $r('app.string.settings_category_title_general') })
              Column() {
                ListRow({ title: $r('app.string.settings_theme'), value: THEME_LABELS[THEMES.indexOf(this.theme)],
                  eid: 'setting_theme', onTap: () => { this.choosing = Choosing.Theme; } })
                Divider().color(AppColors.divider)
                ListRow({ title: $r('app.string.settings_locale'), value: this.languageName(this.locale),
                  eid: 'setting_locale', onTap: () => { this.choosing = Choosing.Language; } })
              }
              .backgroundColor(AppColors.surface)
              .borderRadius(Radius.l)

              SectionHeader({ title: $r('app.string.settings_category_title_cards_overview') })
              Column() {
                ListRow({ title: $r('app.string.settings_column_count_portrait'), value: this.columnsLabel(this.portrait),
                  eid: 'setting_columns_portrait', onTap: () => { this.choosing = Choosing.Portrait; } })
                Divider().color(AppColors.divider)
                ListRow({ title: $r('app.string.settings_column_count_landscape'),
                  value: this.columnsLabel(this.landscape), eid: 'setting_columns_landscape',
                  onTap: () => { this.choosing = Choosing.Landscape; } })
              }
              .backgroundColor(AppColors.surface)
              .borderRadius(Radius.l)

              SectionHeader({ title: $r('app.string.settings_category_title_cards') })
              Column() {
                ToggleRow({ title: $r('app.string.settings_use_volume_keys_navigation'),
                  subtitle: $r('app.string.settings_use_volume_keys_navigation_summary'), isOn: this.volumeKeys,
                  eid: 'setting_volume_keys', onChange: (v: boolean) => {
                    this.volumeKeys = v;
                    this.prefs().setVolumeKeysNavigation(v);
                  } })
                Divider().color(AppColors.divider)
                ToggleRow({ title: $r('app.string.settings_display_barcode_max_brightness'),
                  subtitle: $r('app.string.settings_display_barcode_max_brightness_summary'), isOn: this.maxBright,
                  eid: 'setting_brightness', onChange: (v: boolean) => {
                    this.maxBright = v;
                    this.prefs().setMaxBrightness(v);
                  } })
                Divider().color(AppColors.divider)
                ToggleRow({ title: $r('app.string.settings_keep_screen_on'),
                  subtitle: $r('app.string.settings_keep_screen_on_summary'), isOn: this.keepOn,
                  eid: 'setting_keep_screen_on', onChange: (v: boolean) => {
                    this.keepOn = v;
                    this.prefs().setKeepScreenOn(v);
                  } })
              }
              .backgroundColor(AppColors.surface)
              .borderRadius(Radius.l)
            }
            .padding({ left: Space.l, right: Space.l, bottom: Space.xl })
          }
          .layoutWeight(1)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')

        ContentDialog({
          shown: this.choosing !== Choosing.None,
          title: this.dialogTitle(),
          showCancel: true,
          eid: 'settings_choice_dialog',
          onClose: () => { this.choosing = Choosing.None; },
          content: () => { this.choices(); }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_Settings')
  }
}
