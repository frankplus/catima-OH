// What the app remembers between launches, as Catima keeps it in its shared preferences: the list's sort
// order and direction, which details the tiles show, the group tab last open, and the Settings screen's values.
//
// Usage: `AppPrefs.get(ctx)` (synchronous; the store is opened on first use), then the typed getters and setters.
// A setter writes through at once (flush), so a value survives the app being stopped right after.
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ArchiveFilter, CardOrder, CardQuery } from '../model/CardDb';
import { errText } from './Log';

/** The details a tile can show, as the Display options dialog lists them. */
export enum DisplayOption { NameBelowThumbnail, Note, CardId, Balance, Validity, ArchivedCards }

const DISPLAY_KEYS: string[] = [
  'show_name_below_thumbnail', 'show_note', 'show_card_id', 'show_balance', 'show_validity', 'show_archived_cards'
];
const DISPLAY_DEFAULTS: boolean[] = [false, true, false, true, true, true];

/** Theme choice of the Settings screen. */
export enum ThemeChoice { System = 'system', Light = 'light', Dark = 'dark' }

export class AppPrefs {
  private static instance: AppPrefs | null = null;
  private store: preferences.Preferences;

  private constructor(store: preferences.Preferences) {
    this.store = store;
  }

  static get(ctx: common.Context): AppPrefs {
    if (AppPrefs.instance === null) {
      AppPrefs.instance = new AppPrefs(preferences.getPreferencesSync(ctx, { name: 'catima_prefs' }));
    }
    return AppPrefs.instance;
  }

  private bool(key: string, def: boolean): boolean {
    return this.store.getSync(key, def) as boolean;
  }

  private str(key: string, def: string): string {
    return this.store.getSync(key, def) as string;
  }

  private put(key: string, value: preferences.ValueType): void {
    this.store.putSync(key, value);
    this.store.flush().catch((e: Error) => {
      hilog.error(0x0001, 'Prefs', 'flush failed: %{public}s', errText(e));
    });
  }

  sortOrder(): CardOrder {
    return this.str('sort_order', CardOrder.Alpha) as CardOrder;
  }

  sortDescending(): boolean {
    return this.str('sort_direction', 'Ascending') === 'Descending';
  }

  setSort(order: CardOrder, descending: boolean): void {
    this.put('sort_order', order);
    this.put('sort_direction', descending ? 'Descending' : 'Ascending');
  }

  display(option: DisplayOption): boolean {
    return this.bool(DISPLAY_KEYS[option], DISPLAY_DEFAULTS[option]);
  }

  setDisplay(option: DisplayOption, value: boolean): void {
    this.put(DISPLAY_KEYS[option], value);
  }

  /** The card list's query as the user left it (order, group tab, archived shown or not), without a search. */
  listQuery(): CardQuery {
    const q = new CardQuery();
    q.order = this.sortOrder();
    q.descending = this.sortDescending();
    const g = this.activeGroup();
    q.group = g.length > 0 ? g : null;
    q.archive = this.display(DisplayOption.ArchivedCards) ? ArchiveFilter.All : ArchiveFilter.Unarchived;
    return q;
  }

  /** The name of the group tab last open; '' for All. */
  activeGroup(): string {
    return this.str('active_group', '');
  }

  setActiveGroup(name: string): void {
    this.put('active_group', name);
  }

  theme(): ThemeChoice {
    return this.str('theme', ThemeChoice.System) as ThemeChoice;
  }

  setTheme(t: ThemeChoice): void {
    this.put('theme', t);
  }

  /** The app's language as a BCP 47 tag; '' follows the system. */
  locale(): string {
    return this.str('locale', '');
  }

  setLocale(tag: string): void {
    this.put('locale', tag);
  }

  /** Columns of the card list in portrait (0: automatic). */
  columnsPortrait(): number {
    return this.store.getSync('columns_portrait', 0) as number;
  }

  setColumnsPortrait(n: number): void {
    this.put('columns_portrait', n);
  }

  /** Columns of the card list in landscape (0: automatic). */
  columnsLandscape(): number {
    return this.store.getSync('columns_landscape', 0) as number;
  }

  setColumnsLandscape(n: number): void {
    this.put('columns_landscape', n);
  }

  volumeKeysNavigation(): boolean {
    return this.bool('volume_keys_navigation', false);
  }

  setVolumeKeysNavigation(v: boolean): void {
    this.put('volume_keys_navigation', v);
  }

  maxBrightness(): boolean {
    return this.bool('max_brightness', true);
  }

  setMaxBrightness(v: boolean): void {
    this.put('max_brightness', v);
  }

  keepScreenOn(): boolean {
    return this.bool('keep_screen_on', true);
  }

  setKeepScreenOn(v: boolean): void {
    this.put('keep_screen_on', v);
  }
}

/** The languages the app is translated into, as BCP 47 tags, for the Settings screen's language choice. */
export const APP_LOCALES: string[] = [
  'af', 'ar', 'ast', 'be', 'bg', 'bn', 'bn-IN', 'bs', 'ca', 'cs', 'cy', 'da', 'de', 'el-GR', 'en', 'eo', 'es',
  'es-AR', 'et', 'fa', 'fi', 'fil', 'fr', 'fy', 'gl', 'he', 'hi', 'hr', 'hu', 'id', 'is', 'it', 'ja', 'kn', 'ko',
  'lb', 'lmo', 'lt', 'lv', 'ml', 'mr', 'nb-NO', 'nl', 'oc', 'peo', 'pl', 'pt', 'pt-BR', 'pt-PT', 'ro-RO', 'ru', 'sk',
  'sl', 'sr', 'sv', 'ta', 'ti', 'tr', 'uk', 'vi', 'zh-Hans', 'zh-Hant'
];

/**
 * Applies the stored theme to the whole app: at start only a chosen Light or Dark (System leaves the mode the
 * launch set), and from Settings always (`fromSettings`), so going back to System follows the system again.
 */
export function applyTheme(ctx: common.Context, fromSettings: boolean = false): void {
  const t = AppPrefs.get(ctx).theme();
  if (t === ThemeChoice.System && !fromSettings) {
    return;
  }
  const mode = t === ThemeChoice.Dark ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK :
    t === ThemeChoice.Light ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT :
      ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  try {
    ctx.getApplicationContext().setColorMode(mode);
  } catch (e) {
    hilog.error(0x0001, 'Prefs', 'theme: %{public}s', errText(e));
  }
}

/** Sets the app's language ('' follows the system); the system keeps it across launches. */
export function applyLanguage(ctx: common.Context, tag: string): void {
  AppPrefs.get(ctx).setLocale(tag);
  try {
    i18n.System.setAppPreferredLanguage(tag === '' ? 'default' : tag);
  } catch (e) {
    hilog.error(0x0001, 'Prefs', 'language: %{public}s', errText(e));
  }
}
