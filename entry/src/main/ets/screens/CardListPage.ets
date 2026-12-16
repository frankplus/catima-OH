// Screen "CardList": All cards as a grid of tiles (header colour with the store's initial, name, note, balance, expiry; starred cards first, a star on them). Tap opens a card, long-press starts selecting; the + button opens the scanner. Without a card: the welcome picture, 'Welcome to Catima' and how to add one. Search filters by name and note.
// Keep the root id 'page_CardList', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Size, Space, Type } from '../theme/Theme';
import { AppBar, ConfirmDialog, ContentDialog, Fab, IconButton, Icons } from '../kit/Kit';
import { BackBridge, HomeShown } from '../common/BackBridge';
import { headerColorOf, hostContext } from '../common/CardFormat';
import { editParam } from '../common/Nav';
import { CardDb, CardOrder } from '../model/CardDb';
import { Group, LoyaltyCard } from '../model/LoyaltyCard';
import { AppPrefs, applyTheme, DisplayOption } from '../common/Prefs';
import { shareCards } from '../common/Share';
import { IncomingBridge } from '../common/IncomingBridge';
import { isShareUrl, parseShareUrl } from '../model/ShareUrl';
import { loadPassResults, openPassResult, PassChooser } from '../common/PkpassOpen';
import { PassResult } from '../model/Pkpass';
import { DisplayOptionsContent, SortContent } from '../components/cardlist/ListDialogs';
import { GroupTabs, SearchBar, WelcomeView } from '../components/cardlist/ListParts';
import { OverflowMenu, SelectionMenu } from '../components/cardlist/ListMenus';
import { deleteCardImages } from '../model/CardImages';
import { cardIconUri } from '../common/CardImageIO';
import { CardTile } from '../components/cardlist/CardTile';
import { errText } from '../common/Log';

@ComponentV2
export struct CardListPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local cards: LoyaltyCard[] = [];
  @Local totalCards: number = 0;
  @Local loaded: boolean = false;
  /** Set once the database is open: a reload asked for before that (the home shown again) waits for it. */
  private ready: boolean = false;
  @Local selected: number[] = [];
  @Local searching: boolean = false;
  @Local search: string = '';
  @Local menuShown: boolean = false;
  @Local confirmDelete: boolean = false;
  @Local overflowShown: boolean = false;
  /** The cards of a pass file the app was opened with, while the user chooses one. */
  @Local passResults: PassResult[] = [];
  @Local groups: Group[] = [];
  /** The open group tab's name; '' is All. */
  @Local activeGroup: string = '';
  @Local display: boolean[] = [false, true, false, true, true, true];
  @Local displayShown: boolean = false;
  @Local sortShown: boolean = false;
  @Local order: CardOrder = CardOrder.Alpha;
  @Local descending: boolean = false;
  @Local pendingOrder: CardOrder = CardOrder.Alpha;
  @Local pendingDescending: boolean = false;
  @Local landscape: boolean = false;
  @Local columnsPortrait: number = 0;
  @Local columnsLandscape: number = 0;

  aboutToAppear(): void {
    HomeShown.set(() => { this.reload(); });
    BackBridge.set(() => this.handleBack());
    this.openAndLoad();
    IncomingBridge.listen((uri: string) => { this.openIncoming(uri); });
  }

  /** A link or file the app was opened with: a share link opens the editor with its card. */
  private openIncoming(uri: string): void {
    const card = parseShareUrl(uri);
    if (card !== null) {
      this.pathStack.pushPathByName('CardEdit', editParam({ card: JSON.stringify(card.toJSON()) }));
      return;
    }
    if (isShareUrl(uri)) {
      this.toast($r('app.string.failedParsingImportUriError'));
      return;
    }
    this.openPassFile(uri);
  }

  private async openPassFile(uri: string): Promise<void> {
    try {
      const results = await loadPassResults(this.getUIContext(), uri);
      if (results.length === 1) {
        openPassResult(this.getUIContext(), this.pathStack, results[0], false);
      } else {
        this.passResults = results;
      }
    } catch (e) {
      hilog.error(0x0001, 'CardList', 'pass file: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingFile'));
    }
  }

  aboutToDisappear(): void {
    HomeShown.set(null);
    BackBridge.set(null);
    IncomingBridge.listen(null);
  }

  private prefs(): AppPrefs {
    return AppPrefs.get(hostContext(this.getUIContext()));
  }

  private async openAndLoad(): Promise<void> {
    applyTheme(hostContext(this.getUIContext()));
    const p = this.prefs();
    this.order = p.sortOrder();
    this.descending = p.sortDescending();
    this.activeGroup = p.activeGroup();
    this.display = [0, 1, 2, 3, 4, 5].map((i: number) => p.display(i as DisplayOption));
    try {
      await CardDb.getInstance().init(hostContext(this.getUIContext()));
    } catch (e) {
      hilog.error(0x0001, 'CardList', 'open failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
      return;
    }
    this.ready = true;
    await this.reload();
  }

  private async reload(): Promise<void> {
    if (!this.ready) {
      return;
    }
    this.columnsPortrait = this.prefs().columnsPortrait();
    this.columnsLandscape = this.prefs().columnsLandscape();
    try {
      const db = CardDb.getInstance();
      this.groups = await db.getGroups();
      if (this.activeGroup.length > 0 && !this.groups.some((g: Group) => g.name === this.activeGroup)) {
        this.activeGroup = '';
      }
      const q = this.prefs().listQuery();
      q.search = this.search;
      this.cards = await db.getCards(q);
      this.totalCards = await db.countCards();
      this.selected = this.selected.filter((id: number) => this.cards.some((c: LoyaltyCard) => c.id === id));
    } catch (e) {
      hilog.error(0x0001, 'CardList', 'load failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
    this.loaded = true;
  }

  private handleBack(): boolean {
    if (this.selected.length > 0) {
      this.selected = [];
      return true;
    }
    if (this.searching) {
      this.closeSearch();
      return true;
    }
    return false;
  }

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private isSelected(id: number): boolean {
    return this.selected.includes(id);
  }

  private toggle(id: number): void {
    this.selected = this.isSelected(id) ? this.selected.filter((x: number) => x !== id) : this.selected.concat([id]);
  }

  private tap(card: LoyaltyCard): void {
    if (this.selected.length > 0) {
      this.toggle(card.id);
      return;
    }
    this.pathStack.pushPathByName('CardView', String(card.id));
  }

  private selectedCards(): LoyaltyCard[] {
    return this.cards.filter((c: LoyaltyCard) => this.isSelected(c.id));
  }

  private closeSearch(): void {
    this.searching = false;
    this.search = '';
    this.getUIContext().getFocusController().clearFocus();
    this.reload();
  }

  private async share(): Promise<void> {
    const cards = this.selectedCards();
    try {
      await shareCards(this.getUIContext(), cards);
      this.selected = [];
    } catch (e) {
      hilog.error(0x0001, 'CardList', 'share failed: %{public}s', errText(e));
      this.toast($r('app.string.failedGeneratingShareURL'));
    }
  }

  /** Applies a menu action to the selected cards, then ends the selection and reloads. */
  private async apply(action: string): Promise<void> {
    const db = CardDb.getInstance();
    const ids = this.selected.slice();
    try {
      if (action === 'star' || action === 'unstar') {
        await db.setStarred(ids, action === 'star');
      } else if (action === 'archive' || action === 'unarchive') {
        await db.setArchived(ids, action === 'archive');
      } else if (action === 'delete') {
        await db.deleteCards(ids);
        for (const id of ids) {
          deleteCardImages(hostContext(this.getUIContext()), id);
        }
      }
      this.selected = [];
      await this.reload();
    } catch (e) {
      hilog.error(0x0001, 'CardList', 'action failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  /** Tiles a row: the Settings value for this orientation, or Catima's automatic 2 (portrait) and 4 (landscape). */
  private columns(): number {
    if (this.landscape) {
      return this.columnsLandscape > 0 ? this.columnsLandscape : 4;
    }
    return this.columnsPortrait > 0 ? this.columnsPortrait : 2;
  }

  private selectGroup(name: string): void {
    this.activeGroup = name;
    this.prefs().setActiveGroup(name);
    this.reload();
  }

  private toggleDisplay(i: number, v: boolean): void {
    const next = this.display.slice();
    next[i] = v;
    this.display = next;
    this.prefs().setDisplay(i as DisplayOption, v);
    if (i === DisplayOption.ArchivedCards) {
      this.reload();
    }
  }

  private applySort(): void {
    this.sortShown = false;
    this.order = this.pendingOrder;
    this.descending = this.pendingDescending;
    this.prefs().setSort(this.order, this.descending);
    this.reload();
  }

  @Builder
  overflowMenu() {
    OverflowMenu({ onPick: (screen: string) => {
      this.overflowShown = false;
      this.pathStack.pushPathByName(screen, null);
    } })
  }

  @Builder
  barActions() {
    if (this.totalCards > 0) {
      IconButton({ symbol: Icons.search, label: $r('app.string.action_search'), eid: 'search_button', onTap: () => {
        this.searching = true;
      } })
      IconButton({ symbol: Icons.visible, label: $r('app.string.action_display_options'), eid: 'display_options',
        onTap: () => { this.displayShown = true; } })
      IconButton({ symbol: Icons.sort, label: $r('app.string.sort'), eid: 'sort_button', onTap: () => {
        this.pendingOrder = this.order;
        this.pendingDescending = this.descending;
        this.sortShown = true;
      } })
    }
    IconButton({ symbol: Icons.more, label: $r('app.string.overflowMenu'), eid: 'action_overflow', onTap: () => {
      this.overflowShown = true;
    } })
      .bindMenu(this.overflowShown, this.overflowMenu(), { onDisappear: () => { this.overflowShown = false; } })
  }

  @Builder
  displayContent() {
    DisplayOptionsContent({ values: this.display, onToggle: (i: number, v: boolean) => { this.toggleDisplay(i, v); } })
  }

  @Builder
  sortContent() {
    SortContent({
      order: this.pendingOrder, descending: this.pendingDescending,
      onOrder: (o: CardOrder) => { this.pendingOrder = o; },
      onDescending: (v: boolean) => { this.pendingDescending = v; }
    })
  }

  @Builder
  selectionMenu() {
    SelectionMenu({
      single: this.selected.length === 1,
      anyStarred: this.selectedCards().some((c: LoyaltyCard) => c.isStarred()),
      anyUnstarred: this.selectedCards().some((c: LoyaltyCard) => !c.isStarred()),
      anyArchived: this.selectedCards().some((c: LoyaltyCard) => c.isArchived()),
      anyUnarchived: this.selectedCards().some((c: LoyaltyCard) => !c.isArchived()),
      onPick: (action: string) => { this.menuAction(action); }
    })
  }

  private menuAction(action: string): void {
    this.menuShown = false;
    if (action === 'share') {
      this.share();
    } else if (action === 'duplicate') {
      const id = this.selected[0];
      this.selected = [];
      this.pathStack.pushPathByName('CardEdit', editParam({ duplicateOf: id }));
    } else if (action === 'delete') {
      this.confirmDelete = true;
    } else {
      this.apply(action);
    }
  }

  @Builder
  selectionActions() {
    if (this.selected.length === 1) {
      IconButton({ symbol: Icons.edit, label: $r('app.string.editCardTitle'), eid: 'action_edit', onTap: () => {
        const id = this.selected[0];
        this.selected = [];
        this.pathStack.pushPathByName('CardEdit', editParam({ id: id }));
      } })
    }
    IconButton({ symbol: Icons.more, label: $r('app.string.overflowMenu'), eid: 'action_more', onTap: () => {
      this.menuShown = true;
    } })
      .bindMenu(this.menuShown, this.selectionMenu(), { onDisappear: () => { this.menuShown = false; } })
  }

  @Builder
  noResults() {
    Column() {
      Text(this.search.length === 0 && this.activeGroup.length > 0 ? $r('app.string.noGiftCardsGroup') :
        $r('app.string.noMatchingGiftCards'))
        .id('no_results')
        .fontSize(Type.body)
        .fontColor(AppColors.textSecondary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .padding(Space.xl)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  grid() {
    List({ space: Space.s }) {
      Repeat<LoyaltyCard>(this.cards)
        .each((ri: RepeatItem<LoyaltyCard>) => {
          ListItem() {
            CardTile({
              index: ri.index,
              store: ri.item.store,
              note: ri.item.note,
              cardId: ri.item.cardId,
              balance: ri.item.balance,
              balanceType: ri.item.balanceType,
              validFrom: ri.item.validFrom,
              expiry: ri.item.expiry,
              headerColor: headerColorOf(ri.item),
              starred: ri.item.isStarred(),
              archived: ri.item.isArchived(),
              selected: this.isSelected(ri.item.id),
              showNote: this.display[DisplayOption.Note],
              showCardId: this.display[DisplayOption.CardId],
              showBalance: this.display[DisplayOption.Balance],
              showValidity: this.display[DisplayOption.Validity],
              nameBelowThumbnail: this.display[DisplayOption.NameBelowThumbnail],
              iconUri: cardIconUri(hostContext(this.getUIContext()), ri.item.id),
              onTap: () => { this.tap(ri.item); },
              onLongPress: () => { this.toggle(ri.item.id); }
            })
          }
        })
        .key((c: LoyaltyCard) => `${c.id}_${c.store}_${c.note}_${c.balance}_${c.balanceType}_${c.validFrom}_${c.expiry}_` +
          `${c.headerColor}_${c.starStatus}_${c.archiveStatus}_${this.isSelected(c.id)}_${this.display.join()}_${c.lastUsed}`)
        .virtualScroll()
    }
    .id('card_list')
    .lanes(this.columns(), Space.s)
    .width('100%')
    .layoutWeight(1)
    .padding({ left: Space.s, right: Space.s })
    .contentEndOffset(96)
    .scrollBar(BarState.Off)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        if (this.searching && this.selected.length === 0) {
          SearchBar({
            search: this.search,
            onSearch: (v: string) => {
              this.search = v;
              this.reload();
            },
            onClose: () => { this.closeSearch(); }
          })
        } else {
          AppBar({
            title: $r('app.string.title_CardList'),
            showBack: false,
            actions: () => { this.barActions(); },
            selectionCount: this.selected.length,
            onCloseSelection: () => { this.selected = []; },
            selectionActions: () => { this.selectionActions(); }
          })
        }
        if (this.groups.length > 0 && this.totalCards > 0) {
          GroupTabs({ groups: this.groups, active: this.activeGroup, onSelect: (name: string) => { this.selectGroup(name); } })
        }
        if (this.loaded && this.totalCards === 0) {
          WelcomeView()
            .layoutWeight(1)
        } else if (this.loaded && this.cards.length === 0) {
          this.noResults()
        } else {
          this.grid()
        }
      }
      .width('100%')
      .height('100%')

      if (this.selected.length === 0) {
        Fab({ symbol: Icons.add, label: $r('app.string.action_add'), eid: 'add_card', onTap: () => {
          this.pathStack.pushPathByName('Scan', null);
        } })
      }
      PassChooser({
        results: this.passResults,
        onPick: (r: PassResult) => {
          this.passResults = [];
          openPassResult(this.getUIContext(), this.pathStack, r, false);
        },
        onClose: () => { this.passResults = []; }
      })
      ContentDialog({
        shown: this.displayShown,
        title: $r('app.string.action_display_options'),
        confirmLabel: $r('app.string.ok'),
        showCancel: false,
        eid: 'display_options_dialog',
        onConfirm: () => { this.displayShown = false; },
        onClose: () => { this.displayShown = false; },
        content: () => { this.displayContent(); }
      })
      ContentDialog({
        shown: this.sortShown,
        title: $r('app.string.sort_by'),
        confirmLabel: $r('app.string.sort'),
        confirmId: 'sort_confirm',
        eid: 'sort_dialog',
        onConfirm: () => { this.applySort(); },
        onClose: () => { this.sortShown = false; },
        content: () => { this.sortContent(); }
      })
      ConfirmDialog({
        shown: this.confirmDelete,
        title: this.getUIContext().getHostContext()!.resourceManager
          .getIntPluralStringByNameSync('deleteCardsTitle', this.selected.length, this.selected.length),
        message: this.getUIContext().getHostContext()!.resourceManager
          .getIntPluralStringByNameSync('deleteCardsConfirmation', this.selected.length, this.selected.length),
        confirmLabel: $r('app.string.confirm'),
        cancelLabel: $r('app.string.cancel'),
        destructive: true,
        onConfirm: () => {
          this.confirmDelete = false;
          this.apply('delete');
        },
        onCancel: () => { this.confirmDelete = false; }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.background)
    .onAreaChange((o: Area, n: Area) => { this.landscape = Number(n.width) > Number(n.height); })
    .id('page_CardList')
  }
}

