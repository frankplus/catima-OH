// Screen "CardView": One card as shown at the till: the header in the card's colour with its name, the barcode drawn large with the card ID under it, tap the barcode for full screen. The area under the header cycles between the barcode and the front and back pictures (chevrons, long press); a picture opens full screen too. The bar has favourite, more options (archive, duplicate, delete) and info; previous and next switch to the neighbouring card; the edit button opens the editor.
// Keep the root id 'page_CardView', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { KeyCode } from '@kit.InputKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppColors, Space } from '../theme/Theme';
import { AppBar, ConfirmDialog, Fab, IconButton, Icons } from '../kit/Kit';
import { colorString, headerColorOf, hostContext } from '../common/CardFormat';
import { cardInfoText } from '../common/CardInfo';
import { editParam } from '../common/Nav';
import { setCardWindowMode } from '../common/WindowUtil';
import { AppPrefs } from '../common/Prefs';
import { shareCards } from '../common/Share';
import { CardDb } from '../model/CardDb';
import { isSupportedFormat, isValidFor } from '../model/CatimaBarcode';
import { LoyaltyCard } from '../model/LoyaltyCard';
import { deleteCardImages, ImageLocationType } from '../model/CardImages';
import { loadCardImage } from '../common/CardImageIO';
import { CardHeader } from '../components/cardview/CardHeader';
import { CardMedia, CardMediaType, cardMediaTypes } from '../components/cardview/CardMedia';
import { BarcodeFullscreen, ImageFullscreen } from '../components/cardview/CardFullscreen';
import { BalanceDialog } from '../components/cardview/BalanceDialog';
import { CardViewBottomBar } from '../components/cardview/CardViewBottomBar';
import { errText } from '../common/Log';

@ComponentV2
export struct CardViewPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local routeParam: string = '';
  @Local card: LoyaltyCard | null = null;
  @Local groups: string[] = [];
  @Local notFound: boolean = false;
  @Local neighbours: number = 0;
  @Local fullscreen: boolean = false;
  @Local zoom: number = 100;
  @Local menuShown: boolean = false;
  @Local confirmDelete: boolean = false;
  @Local infoShown: boolean = false;
  @Local cardIdShown: boolean = false;
  @Local balanceShown: boolean = false;
  @Local front: image.PixelMap | null = null;
  @Local back: image.PixelMap | null = null;
  @Local icon: image.PixelMap | null = null;
  /** Which of the barcode and pictures the main area shows (an index into cardMediaTypes). */
  @Local mediaIndex: number = 0;
  /** The picture shown full screen, or null. */
  @Local viewing: ImageLocationType | null = null;
  private cardIdNum: number = -1;

  private ctx() {
    return hostContext(this.getUIContext());
  }

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async load(): Promise<void> {
    const db = CardDb.getInstance();
    await db.init(this.ctx());
    try {
      const card = await db.getCard(this.cardIdNum);
      if (card === null) {
        this.notFound = true;
        this.card = null;
        this.toast($r('app.string.noCardExistsError'));
        return;
      }
      this.card = card;
      this.zoom = card.zoomLevel;
      this.groups = await db.getCardGroups(card.id);
      await this.loadImages(card.id);
      this.neighbours = (await db.getCards(AppPrefs.get(this.ctx()).listQuery())).length;
      await db.markUsed(card.id);
      if (card.barcodeType !== null && card.barcodeType.length > 0 && !isSupportedFormat(card.barcodeType)) {
        this.toast($r('app.string.unsupportedBarcodeType'));
      }
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'load failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
  }

  /** The card's pictures; a failed read leaves them out and says so, as Catima's image viewer does. */
  private async loadImages(cardId: number): Promise<void> {
    try {
      this.front = await loadCardImage(this.ctx(), cardId, ImageLocationType.front);
      this.back = await loadCardImage(this.ctx(), cardId, ImageLocationType.back);
      this.icon = await loadCardImage(this.ctx(), cardId, ImageLocationType.icon);
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'images failed: %{public}s', errText(e));
      this.toast($r('app.string.failedToRetrieveImageFile'));
    }
    // An edit may have removed a picture: keep the area on one that is still there.
    const n = cardMediaTypes(this.hasBarcode(), this.front, this.back).length;
    this.mediaIndex = Math.max(0, Math.min(this.mediaIndex, n - 1));
  }

  private openMedia(t: CardMediaType): void {
    if (t === CardMediaType.barcode) {
      this.fullscreen = true;
    } else {
      this.viewing = t === CardMediaType.front ? ImageLocationType.front : ImageLocationType.back;
    }
  }

  private viewingPicture(): image.PixelMap | null {
    if (this.viewing === ImageLocationType.front) {
      return this.front;
    }
    return this.viewing === ImageLocationType.back ? this.back : this.icon;
  }

  private viewingTitle(): Resource {
    if (this.viewing === ImageLocationType.front) {
      return $r('app.string.frontImageDescription');
    }
    return this.viewing === ImageLocationType.back ? $r('app.string.backImageDescription') :
      $r('app.string.thumbnailDescription');
  }

  private hasBarcode(): boolean {
    const c = this.card;
    return c !== null && isSupportedFormat(c.barcodeType) && isValidFor(c.barcodeValue(), c.barcodeType ?? '');
  }

  /** With the setting on, volume up and down show the previous and next card, as in Catima. */
  private volumeKey(e: KeyEvent): boolean {
    const up = e.keyCode === KeyCode.KEYCODE_VOLUME_UP;
    if ((!up && e.keyCode !== KeyCode.KEYCODE_VOLUME_DOWN) || !AppPrefs.get(this.ctx()).volumeKeysNavigation()) {
      return false;
    }
    if (e.type === KeyType.Down) {
      this.go(up ? -1 : 1);
    }
    return true;
  }

  private async go(step: number): Promise<void> {
    try {
      const cards = await CardDb.getInstance().getCards(AppPrefs.get(this.ctx()).listQuery());
      const at = cards.findIndex((c: LoyaltyCard) => c.id === this.cardIdNum);
      if (cards.length < 2 || at < 0) {
        return;
      }
      this.cardIdNum = cards[(at + step + cards.length) % cards.length].id;
      this.fullscreen = false;
      this.viewing = null;
      this.mediaIndex = 0;
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'navigate failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
  }

  private async share(): Promise<void> {
    if (this.card === null) {
      return;
    }
    try {
      await shareCards(this.getUIContext(), [this.card]);
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'share failed: %{public}s', errText(e));
      this.toast($r('app.string.failedGeneratingShareURL'));
    }
  }

  private async setStar(starred: boolean): Promise<void> {
    try {
      await CardDb.getInstance().setStarred([this.cardIdNum], starred);
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'star failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async setArchived(archived: boolean): Promise<void> {
    try {
      await CardDb.getInstance().setArchived([this.cardIdNum], archived);
      await this.load();
      this.toast(archived ? $r('app.string.archived') : $r('app.string.unarchived'));
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'archive failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async deleteCard(): Promise<void> {
    try {
      await CardDb.getInstance().deleteCards([this.cardIdNum]);
      deleteCardImages(this.ctx(), this.cardIdNum);
      this.pathStack.pop();
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'delete failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async saveBalance(balance: string): Promise<void> {
    try {
      await CardDb.getInstance().setBalance(this.cardIdNum, balance);
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'balance failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async saveZoom(): Promise<void> {
    try {
      await CardDb.getInstance().setZoom(this.cardIdNum, this.zoom, this.card?.zoomLevelWidth ?? 100);
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'zoom failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private copyCardId(): void {
    const value = this.card?.cardId ?? '';
    if (value.length === 0) {
      this.toast($r('app.string.nothing_to_copy'));
      return;
    }
    try {
      pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
      this.toast($r('app.string.copied_to_clipboard'));
    } catch (e) {
      hilog.error(0x0001, 'CardView', 'copy failed: %{public}s', errText(e));
    }
  }

  @Builder
  barActions() {
    if (this.card !== null) {
      IconButton({ symbol: Icons.share, label: $r('app.string.share'), eid: 'action_share', onTap: () => {
        this.share();
      } })
      if (this.card.isStarred()) {
        IconButton({ symbol: Icons.starFilled, label: $r('app.string.unstar'), eid: 'action_unstar', onTap: () => {
          this.setStar(false);
        } })
      } else {
        IconButton({ symbol: Icons.star, label: $r('app.string.star'), eid: 'action_star', onTap: () => {
          this.setStar(true);
        } })
      }
      IconButton({ symbol: Icons.more, label: $r('app.string.overflowMenu'), eid: 'action_more', onTap: () => {
        this.menuShown = true;
      } })
        .bindMenu(this.menuShown, this.overflowMenu(), { onDisappear: () => { this.menuShown = false; } })
    }
  }

  @Builder
  overflowMenu() {
    Menu() {
      if (this.card?.isArchived() ?? false) {
        MenuItem({ content: $r('app.string.unarchive') }).id('menu_unarchive').onClick(() => {
          this.menuShown = false;
          this.setArchived(false);
        })
      } else {
        MenuItem({ content: $r('app.string.archive') }).id('menu_archive').onClick(() => {
          this.menuShown = false;
          this.setArchived(true);
        })
      }
      MenuItem({ content: $r('app.string.duplicateCard') }).id('menu_duplicate').onClick(() => {
        this.menuShown = false;
        this.pathStack.pushPathByName('CardEdit', editParam({ duplicateOf: this.cardIdNum }));
      })
      MenuItem({ content: $r('app.string.delete') }).id('menu_delete').onClick(() => {
        this.menuShown = false;
        this.confirmDelete = true;
      })
    }
  }

  @Builder
  cardContent() {
    Column({ space: Space.l }) {
      Row() {
        CardHeader({
          store: this.card?.store ?? '', color: headerColorOf(this.card ?? new LoyaltyCard()), icon: this.icon,
          onTap: () => {
            if (this.icon !== null) {
              this.viewing = ImageLocationType.icon;
            } else {
              this.toast($r('app.string.icon_header_click_text'));
            }
          },
          onLongPress: () => { this.pathStack.pushPathByName('CardEdit', editParam({ id: this.cardIdNum })); }
        })
      }
      .width('100%')
      .padding({ left: 60, right: 60 })
      Row() {
        CardMedia({
          barcodeValue: this.card?.barcodeValue() ?? '', format: this.card?.barcodeType ?? '',
          hasBarcode: this.hasBarcode(), cardId: this.card?.cardId ?? '', front: this.front, back: this.back,
          index: this.mediaIndex,
          onIndex: (i: number) => { this.mediaIndex = i; },
          onOpen: (t: CardMediaType) => { this.openMedia(t); },
          onCardIdTap: () => { this.cardIdShown = true; },
          onCardIdLongPress: () => { this.copyCardId(); }
        })
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ top: Space.s, bottom: Space.xxl })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        if (this.viewing !== null && this.card !== null) {
          ImageFullscreen({ picture: this.viewingPicture(), title: this.viewingTitle(), onClose: () => {
            this.viewing = null;
          } })
        } else if (this.fullscreen && this.card !== null) {
          BarcodeFullscreen({
            barcodeValue: this.card.barcodeValue(), format: this.card.barcodeType ?? '', cardId: this.card.cardId,
            zoom: this.zoom, sliderColor: colorString(headerColorOf(this.card)),
            onZoom: (z: number, done: boolean) => {
              this.zoom = z;
              if (done) {
                this.saveZoom();
              }
            },
            onClose: () => { this.fullscreen = false; }
          })
        } else {
          Column() {
            AppBar({
              title: this.card?.store ?? $r('app.string.title_CardView'),
              titleId: 'card_view_title',
              onBack: () => { this.pathStack.pop(); },
              actions: () => { this.barActions(); }
            })
            if (this.card !== null) {
              this.cardContent()
              CardViewBottomBar({
                color: headerColorOf(this.card),
                showNavigation: this.neighbours > 1,
                showInfo: this.card.note.length > 0 || this.groups.length > 0 || this.card.hasBalance() ||
                  this.card.validFrom !== null || this.card.expiry !== null,
                showBalance: this.card.hasBalance(),
                onPrevious: () => { this.go(-1); },
                onNext: () => { this.go(1); },
                onInfo: () => { this.infoShown = true; },
                onBalance: () => { this.balanceShown = true; }
              })
            }
          }
          .width('100%')
          .height('100%')

          if (this.card !== null) {
            Fab({ symbol: Icons.edit, label: $r('app.string.edit'), eid: 'edit_card', onTap: () => {
              this.pathStack.pushPathByName('CardEdit', editParam({ id: this.cardIdNum }));
            } })
              .margin({ bottom: 40 })
          }
        }
        ConfirmDialog({
          shown: this.confirmDelete,
          title: $r('app.string.deleteTitle'),
          message: $r('app.string.deleteConfirmation'),
          confirmLabel: $r('app.string.confirm'),
          cancelLabel: $r('app.string.cancel'),
          destructive: true,
          onConfirm: () => {
            this.confirmDelete = false;
            this.deleteCard();
          },
          onCancel: () => { this.confirmDelete = false; }
        })
        ConfirmDialog({
          shown: this.infoShown,
          title: this.card?.store ?? '',
          message: this.card !== null ? cardInfoText(this.ctx(), this.card, this.groups) : '',
          confirmLabel: $r('app.string.ok'),
          showCancel: false,
          onConfirm: () => { this.infoShown = false; },
          onCancel: () => { this.infoShown = false; }
        })
        ConfirmDialog({
          shown: this.cardIdShown,
          title: $r('app.string.cardId'),
          message: this.card?.cardId ?? '',
          confirmLabel: $r('app.string.ok'),
          cancelLabel: $r('app.string.copy_value'),
          onConfirm: () => { this.cardIdShown = false; },
          onCancel: () => {
            this.cardIdShown = false;
            this.copyCardId();
          }
        })
        BalanceDialog({
          shown: this.balanceShown,
          balance: this.card?.balance ?? '0',
          currency: this.card?.balanceType ?? null,
          onSave: (b: string) => {
            this.balanceShown = false;
            this.saveBalance(b);
          },
          onClose: () => { this.balanceShown = false; }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
      .focusable(true)
      .defaultFocus(true)
      .onKeyEvent((e: KeyEvent) => this.volumeKey(e))
    }
    .hideTitleBar(true)
    .id('page_CardView')
    .onReady((ctx: NavDestinationContext) => {
      this.routeParam = ctx.pathInfo.param as string;
      this.cardIdNum = Number(this.routeParam);
    })
    .onShown(() => {
      this.load();
      setCardWindowMode(this.ctx(), AppPrefs.get(this.ctx()).maxBrightness(), AppPrefs.get(this.ctx()).keepScreenOn());
    })
    .onHidden(() => {
      setCardWindowMode(this.ctx(), false, false);
    })
    .onBackPressed(() => {
      if (this.viewing !== null) {
        this.viewing = null;
        return true;
      }
      if (this.fullscreen) {
        this.fullscreen = false;
        return true;
      }
      return false;
    })
  }
}
