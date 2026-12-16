// Screen "CardEdit": The fields of a card in three tabs. Card: thumbnail, name, card ID, barcode value, barcode type with a preview, 'Edit barcode'. Options: note, groups, currency and balance, valid from, expiry date. Photos: front and back picture. The save button stores it; leaving with changes asks first.
// Keep the root id 'page_CardEdit', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Radius, Size, Space, Type } from '../theme/Theme';
import { AppBar, ConfirmDialog, ContentDialog, Fab, Icons, TextField } from '../kit/Kit';
import { colorString, defaultHeaderColor, hostContext, parseBalance } from '../common/CardFormat';
import { EditParams, parseEditParam } from '../common/Nav';
import { CardDb } from '../model/CardDb';
import { isValidFor } from '../model/CatimaBarcode';
import { Group, LoyaltyCard, LoyaltyCardData } from '../model/LoyaltyCard';
import { IMAGE_LOCATION_TYPES, ImageLocationType, saveCardImage } from '../model/CardImages';
import { encodePng, loadCardImage } from '../common/CardImageIO';
import { CardFields } from '../components/cardedit/CardFields';
import { EditDraft } from '../components/cardedit/EditDraft';
import { OptionsFields } from '../components/cardedit/OptionsFields';
import { PhotosFields } from '../components/cardedit/PhotosFields';
import {
  ImageAction, ImageActionList, imageActions, imageDialogTitle, ImagePicking
} from '../components/cardedit/ImageActions';
import { ScanResult } from './ScanPage';
import { errText } from '../common/Log';

/** The header colours offered: Catima's tile colours, then Material colours. */
const SWATCHES: number[] = [
  0xFFF16364, 0xFFF58559, 0xFFF9A43E, 0xFF67BF74, 0xFF59A2BE, 0xFF2093CD, 0xFFAD62A7,
  0xFFF44336, 0xFFE91E63, 0xFF9C27B0, 0xFF673AB7, 0xFF3F51B5, 0xFF2196F3, 0xFF03A9F4, 0xFF00BCD4,
  0xFF009688, 0xFF4CAF50, 0xFF8BC34A, 0xFFCDDC39, 0xFFFFEB3B, 0xFFFFC107, 0xFFFF9800, 0xFFFF5722,
  0xFF795548, 0xFF9E9E9E, 0xFF607D8B, 0xFF000000, 0xFFFFFFFF
];

@ComponentV2
export struct CardEditPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local routeParam: string = '';
  @Local draft: EditDraft = new EditDraft();
  @Local tab: number = 0;
  @Local saving: boolean = false;
  @Local confirmLeave: boolean = false;
  @Local colorShown: boolean = false;
  @Local barcodeIdShown: boolean = false;
  @Local barcodeIdText: string = '';
  /** Every group, for the Options tab's chips. */
  @Local allGroups: string[] = [];
  @Local imageShown: boolean = false;
  @Local imageTarget: ImageLocationType = ImageLocationType.front;
  private params: EditParams = {};
  private original: LoyaltyCard = new LoyaltyCard();
  private tabs: TabsController = new TabsController();

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private picking(): ImagePicking {
    return new ImagePicking(this.getUIContext(), hostContext(this.getUIContext()));
  }

  private async load(): Promise<void> {
    const ctx = hostContext(this.getUIContext());
    const db = CardDb.getInstance();
    await db.init(ctx);
    try {
      const sourceId = this.params.id ?? this.params.duplicateOf;
      if (sourceId !== undefined) {
        const card = await db.getCard(sourceId);
        if (card === null) {
          this.toast($r('app.string.noCardExistsError'));
          this.pathStack.pop();
          return;
        }
        this.original = card;
        if (this.params.duplicateOf !== undefined) {
          this.original = card.copy();
          this.original.id = -1;
          this.original.starStatus = 0;
          this.original.lastUsed = 0;
          this.original.archiveStatus = 0;
        }
      } else if (this.params.card !== undefined && this.params.card.length > 0) {
        this.original = LoyaltyCard.fromJSON(JSON.parse(this.params.card) as LoyaltyCardData);
        this.original.id = -1;
      } else {
        this.original = new LoyaltyCard();
        this.original.cardId = this.params.cardId ?? '';
        this.original.barcodeType = this.params.barcodeType !== undefined && this.params.barcodeType.length > 0 ?
          this.params.barcodeType : null;
      }
      const draft = EditDraft.from(this.original);
      this.allGroups = (await db.getGroups()).map((g: Group) => g.name);
      if (sourceId !== undefined) {
        draft.groups = await db.getCardGroups(sourceId);
        draft.front = await loadCardImage(ctx, sourceId, ImageLocationType.front);
        draft.back = await loadCardImage(ctx, sourceId, ImageLocationType.back);
        draft.icon = await loadCardImage(ctx, sourceId, ImageLocationType.icon);
      }
      this.draft = draft;
      await this.preload(ImageLocationType.front, this.params.frontImage);
      await this.preload(ImageLocationType.back, this.params.backImage);
      await this.preload(ImageLocationType.icon, this.params.iconImage);
      this.draft.changed = this.draft.changed || this.params.duplicateOf !== undefined || this.params.card !== undefined;
    } catch (e) {
      hilog.error(0x0001, 'CardEdit', 'load failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
  }

  /** A picture that comes with a card from a share link or a pass: a file in the cache directory. */
  private async preload(type: ImageLocationType, path: string | undefined): Promise<void> {
    if (path !== undefined && path.length > 0) {
      await this.picking().load(this.draft, type, path, false);
    }
  }

  /**
   * Writes the pictures after the card is stored, as Catima's save does: a new card all three (none removes a
   * file an earlier card of that id left), an edited one those set or removed in the editor.
   */
  private async saveImages(cardId: number, all: boolean): Promise<void> {
    const ctx = hostContext(this.getUIContext());
    const types = all ? IMAGE_LOCATION_TYPES : this.draft.imagesChanged;
    for (const type of types) {
      const pm = this.draft.imageOf(type);
      saveCardImage(ctx, cardId, type, pm !== null ? await encodePng(pm) : null);
    }
  }

  private isNew(): boolean {
    return this.params.id === undefined;
  }

  private async save(): Promise<void> {
    const d = this.draft;
    d.storeError = d.store.trim().length === 0;
    d.cardIdError = d.cardId.length === 0;
    const balance = parseBalance(d.balanceText, d.currency);
    d.balanceError = balance === null;
    if (d.storeError || d.cardIdError) {
      this.tab = 0;
      this.tabs.changeIndex(0);
      return;
    }
    if (balance === null) {
      this.tab = 1;
      this.tabs.changeIndex(1);
      return;
    }
    if (d.barcodeType !== null && !isValidFor(d.barcodeValue(), d.barcodeType)) {
      this.toast($r('app.string.wrongValueForBarcodeType'));
      return;
    }
    const card = this.original.copy();
    card.store = d.store.trim();
    card.note = d.note;
    card.cardId = d.cardId;
    card.barcodeId = d.barcodeId;
    card.barcodeType = d.barcodeType;
    card.barcodeEncoding = d.barcodeType !== null ? d.barcodeEncoding : null;
    card.balance = balance;
    card.balanceType = d.currency;
    card.validFrom = d.validFrom;
    card.expiry = d.expiry;
    card.headerColor = d.headerColor ?? defaultHeaderColor(card.store);
    this.saving = true;
    try {
      const db = CardDb.getInstance();
      this.getUIContext().getFocusController().clearFocus();
      if (this.isNew()) {
        card.id = -1;
        const id = await db.insertCard(card);
        await this.saveImages(id, true);
        await db.setCardGroups(id, d.groups);
        this.pathStack.replacePathByName('CardView', String(id), false);
      } else {
        await db.updateCard(card);
        await this.saveImages(card.id, false);
        await db.setCardGroups(card.id, d.groups);
        this.pathStack.pop();
      }
    } catch (e) {
      hilog.error(0x0001, 'CardEdit', 'save failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
    this.saving = false;
  }

  private editBarcode(): void {
    this.pathStack.pushPathByName('Scan', 'return', (info: PopInfo) => {
      const r = info.result as ScanResult;
      if (r === undefined || r === null) {
        return;
      }
      this.draft.cardId = r.cardId;
      this.draft.barcodeId = null;
      this.draft.barcodeType = r.barcodeType.length > 0 ? r.barcodeType : null;
      this.draft.cardIdError = false;
      this.draft.touch();
    });
  }

  private openImageOptions(type: ImageLocationType): void {
    this.imageTarget = type;
    this.imageShown = true;
  }

  private async imageAction(a: ImageAction): Promise<void> {
    this.imageShown = false;
    const target = this.imageTarget;
    try {
      if (a === ImageAction.remove) {
        this.draft.setImage(target, null);
      } else if (a === ImageAction.selectColor) {
        this.colorShown = true;
      } else if (a === ImageAction.takePhoto) {
        await this.picking().fromCamera(this.draft, target);
      } else if (a === ImageAction.gallery) {
        await this.picking().fromGallery(this.draft, target);
      } else {
        const source = a === ImageAction.useFront ? this.draft.front : this.draft.back;
        if (source !== null) {
          await this.picking().useAsIcon(this.draft, source);
        }
      }
    } catch (e) {
      hilog.error(0x0001, 'CardEdit', 'image action failed: %{public}s', errText(e));
      this.toast($r('app.string.errorReadingImage'));
    }
  }

  /** Catima's colour choice: the header takes the colour and the thumbnail picture goes. */
  private pickColor(c: number): void {
    this.draft.headerColor = c;
    if (this.draft.icon !== null) {
      this.draft.setImage(ImageLocationType.icon, null);
    }
    this.draft.touch();
    this.colorShown = false;
  }

  private leave(): boolean {
    if (this.draft.changed) {
      this.confirmLeave = true;
      return true;
    }
    return false;
  }

  @Builder
  tabBar(index: number, label: ResourceStr, eid: string) {
    Column() {
      Text(label)
        .id(eid)
        .fontSize(Type.body)
        .fontWeight(this.tab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.tab === index ? AppColors.brand : AppColors.textSecondary)
        .layoutWeight(1)
      Divider()
        .strokeWidth(3)
        .color(this.tab === index ? AppColors.brand : Color.Transparent)
        .width('60%')
    }
    .width('100%')
    .height(Size.button)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  colorContent() {
    Grid() {
      ForEach(SWATCHES, (c: number, i: number) => {
        GridItem() {
          Stack() {
            if ((this.draft.headerColor ?? defaultHeaderColor(this.draft.store)) === c) {
              SymbolGlyph(Icons.check).fontSize(Size.icon).fontColor([$r('app.color.card_text_light')])
            }
          }
          .id(`color_${i}`)
          .width(Size.tap)
          .height(Size.tap)
          .borderRadius(Size.tap / 2)
          .borderWidth(1)
          .borderColor(AppColors.divider)
          .backgroundColor(colorString(c))
          .onClick(() => { this.pickColor(c); })
        }
      }, (c: number, i: number) => `${i}_${c}`)
    }
    .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
    .rowsGap(Space.m)
    .columnsGap(Space.s)
    .width('100%')
    .height(4 * Size.tap + 3 * Space.m)
  }

  @Builder
  imageContent() {
    ImageActionList({
      actions: imageActions(this.draft, this.imageTarget),
      onAction: (a: ImageAction) => { this.imageAction(a); }
    })
  }

  @Builder
  barcodeIdContent() {
    TextField({ text: this.barcodeIdText, eid: 'barcode_id_input', onChange: (v: string) => { this.barcodeIdText = v; } })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({
            title: this.isNew() ? $r('app.string.addCardTitle') : $r('app.string.editCardTitle'),
            onBack: () => {
              if (!this.leave()) {
                this.pathStack.pop();
              }
            }
          })
          Tabs({ index: this.tab, controller: this.tabs }) {
            TabContent() {
              Scroll() {
                CardFields({
                  draft: this.draft,
                  onEditBarcode: () => { this.editBarcode(); },
                  onThumbnail: () => { this.openImageOptions(ImageLocationType.icon); },
                  onSetBarcodeId: () => {
                    this.barcodeIdText = this.draft.barcodeValue();
                    this.barcodeIdShown = true;
                  }
                })
              }
              .align(Alignment.Top)
              .padding({ bottom: 128 })
            }
            .tabBar(this.tabBar(0, $r('app.string.card'), 'tab_card'))
            TabContent() {
              Scroll() {
                OptionsFields({ draft: this.draft, allGroups: this.allGroups })
              }
              .align(Alignment.Top)
              .padding({ bottom: 128 })
            }
            .tabBar(this.tabBar(1, $r('app.string.options'), 'tab_options'))
            TabContent() {
              Scroll() {
                PhotosFields({ draft: this.draft, onPick: (t: ImageLocationType) => { this.openImageOptions(t); } })
              }
              .align(Alignment.Top)
              .padding({ bottom: 128 })
            }
            .tabBar(this.tabBar(2, $r('app.string.photos'), 'tab_photos'))
          }
          .layoutWeight(1)
          .barHeight(Size.button)
          .onChange((i: number) => { this.tab = i; })
        }
        .width('100%')
        .height('100%')

        Fab({ symbol: Icons.save, label: $r('app.string.save'), eid: 'save_card', onTap: () => {
          if (!this.saving) {
            this.save();
          }
        } })
        ConfirmDialog({
          shown: this.confirmLeave,
          title: $r('app.string.leaveWithoutSaveTitle'),
          message: $r('app.string.leaveWithoutSaveConfirmation'),
          confirmLabel: $r('app.string.confirm'),
          cancelLabel: $r('app.string.cancel'),
          onConfirm: () => {
            this.confirmLeave = false;
            this.pathStack.pop();
          },
          onCancel: () => { this.confirmLeave = false; }
        })
        ContentDialog({
          shown: this.colorShown,
          title: $r('app.string.selectColor'),
          eid: 'color_dialog',
          onClose: () => { this.colorShown = false; },
          content: () => { this.colorContent(); }
        })
        ContentDialog({
          shown: this.imageShown,
          title: imageDialogTitle(this.imageTarget),
          eid: 'image_dialog',
          onClose: () => { this.imageShown = false; },
          content: () => { this.imageContent(); }
        })
        ContentDialog({
          shown: this.barcodeIdShown,
          title: $r('app.string.setBarcodeId'),
          confirmLabel: $r('app.string.ok'),
          eid: 'barcode_id_dialog',
          onConfirm: () => {
            this.draft.barcodeId = this.barcodeIdText.length > 0 && this.barcodeIdText !== this.draft.cardId ?
              this.barcodeIdText : null;
            this.draft.touch();
            this.barcodeIdShown = false;
          },
          onClose: () => { this.barcodeIdShown = false; },
          content: () => { this.barcodeIdContent(); }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_CardEdit')
    .onReady((ctx: NavDestinationContext) => {
      this.routeParam = ctx.pathInfo.param as string;
      this.params = parseEditParam(this.routeParam);
      this.load();
    })
    .onBackPressed(() => this.leave())
  }
}
