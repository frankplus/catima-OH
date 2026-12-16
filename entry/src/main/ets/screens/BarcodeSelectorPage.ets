// Screen "BarcodeSelector": Type the ID written on the card; every barcode type that can carry it is drawn below, and tapping one opens the editor with that ID and type. 'No barcode' keeps only the ID.
// Keep the root id 'page_BarcodeSelector', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { AppColors, Radius, Size, Space, Type } from '../theme/Theme';
import { AppBar } from '../kit/Kit';
import { BARCODE_FORMATS, BARCODE_PRETTY_NAMES, isValidFor } from '../model/CatimaBarcode';
import { BarcodeImage } from '../components/BarcodeImage';
import { ScanResult } from './ScanPage';
import { openNewCard } from '../common/Nav';

@ComponentV2
export struct BarcodeSelectorPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local routeParam: string = '';
  @Local cardId: string = '';
  /** The value the previews are drawn for: the typed text, a moment after the typing stops. */
  @Local shown: string = '';
  private timer: number = -1;

  private typed(v: string): void {
    this.cardId = v;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => { this.shown = this.cardId; }, 250);
  }

  private pick(index: number): void {
    const format = BARCODE_FORMATS[index];
    if (!isValidFor(this.shown, format)) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.wrongValueForBarcodeType') });
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    if (this.routeParam === 'return') {
      // The editor asked the scanner for a barcode: the scanner hands it back.
      const r: ScanResult = { cardId: this.shown, barcodeType: format };
      this.pathStack.pop(r);
    } else {
      openNewCard(this.pathStack, this.shown, format);
    }
  }

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({ title: $r('app.string.selectBarcodeTitle'), onBack: () => { this.pathStack.pop(); } })
          Column({ space: Space.m }) {
            Text($r('app.string.manually_enter_barcode_instructions'))
              .width('100%')
              .fontSize(Type.body)
              .fontColor(AppColors.textPrimary)
            Row({ space: Space.m }) {
              Text($r('app.string.cardId'))
                .fontSize(Type.body)
                .fontColor(AppColors.textPrimary)
              TextInput({ text: this.cardId, placeholder: $r('app.string.port_card_id_example') })
                .id('card_id_input')
                .layoutWeight(1)
                .fontSize(Type.body)
                .defaultFocus(true)
                .onChange((v: string) => { this.typed(v); })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: Space.l, right: Space.l, top: Space.s, bottom: Space.s })

          List({ space: Space.s }) {
            ForEach(BARCODE_FORMATS, (format: string, index: number) => {
              ListItem() {
                SelectorRow({
                  index: index, format: format, name: BARCODE_PRETTY_NAMES[index], value: this.shown,
                  onPick: () => { this.pick(index); }
                })
              }
            }, (format: string, index: number) => `${index}_${format}`)
          }
          .id('barcode_list')
          .width('100%')
          .layoutWeight(1)
          .padding({ left: Space.l, right: Space.l })
          .contentEndOffset(Space.xl)
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_BarcodeSelector')
    .onReady((ctx: NavDestinationContext) => {
      this.routeParam = (ctx.pathInfo.param as string) ?? '';
    })
  }
}

/** One barcode type: its name and the value drawn in it, or that the value cannot be. */
@ComponentV2
struct SelectorRow {
  @Param index: number = 0;
  @Param format: string = '';
  @Param name: string = '';
  @Param value: string = '';
  @Event onPick: () => void = () => {};

  build() {
    Column({ space: Space.s }) {
      Text(this.name)
        .fontSize(Type.subtitle)
        .fontColor(AppColors.textPrimary)
      if (this.value.length > 0 && isValidFor(this.value, this.format)) {
        BarcodeImage({ value: this.value, format: this.format, fill: true, padded: false, onTap: () => { this.onPick(); } })
          .borderRadius(Radius.s)
          .clip(true)
          .height(72)
      } else {
        Text($r('app.string.wrongValueForBarcodeType'))
          .fontSize(Type.secondary)
          .fontColor(AppColors.textSecondary)
          .constraintSize({ minHeight: Size.icon })
      }
    }
    .id(`barcode_type_${this.index}`)
    .width('100%')
    .padding(Space.m)
    .borderRadius(Radius.m)
    .backgroundColor(AppColors.surface)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => { this.onPick(); })
  }
}
