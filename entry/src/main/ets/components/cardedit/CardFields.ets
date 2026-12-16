// The editor's "Card" tab: the thumbnail (the card's icon picture, or its letter on the header colour) with the name, the card ID, the barcode value and type with a
// preview of the barcode, and "Edit barcode" (scan or type it again).
import { AppColors, Radius, Size, Space, Type } from '../../theme/Theme';
import { Icons, SecondaryButton, TextField } from '../../kit/Kit';
import { colorString, defaultHeaderColor, foregroundColorOf, tileLetter } from '../../common/CardFormat';
import { BARCODE_FORMATS, isValidFor, prettyName } from '../../model/CatimaBarcode';
import { BarcodeImage } from '../BarcodeImage';
import { EditDraft } from './EditDraft';

const ENCODINGS: string[] = ['ISO-8859-1', 'UTF-8'];

@ComponentV2
export struct CardFields {
  @Param @Require draft: EditDraft;
  @Event onEditBarcode: () => void = () => {};
  /** The thumbnail was tapped: the page opens its options (colour, photo, picture). */
  @Event onThumbnail: () => void = () => {};
  @Event onSetBarcodeId: () => void = () => {};

  private headerColor(): number {
    return this.draft.headerColor ?? defaultHeaderColor(this.draft.store);
  }

  private typeOptions(): SelectOption[] {
    const ctx = this.getUIContext().getHostContext()!;
    const out: SelectOption[] = [{ value: ctx.resourceManager.getStringByNameSync('noBarcode') }];
    for (const f of BARCODE_FORMATS) {
      out.push({ value: prettyName(f) });
    }
    return out;
  }

  private idOptions(): SelectOption[] {
    const rm = this.getUIContext().getHostContext()!.resourceManager;
    return [{ value: rm.getStringByNameSync('sameAsCardId') }, { value: rm.getStringByNameSync('setBarcodeId') }];
  }

  private idLabel(): ResourceStr {
    return this.draft.barcodeId !== null ? this.draft.barcodeId : $r('app.string.sameAsCardId');
  }

  private typeLabel(): ResourceStr {
    return this.draft.barcodeType !== null ? prettyName(this.draft.barcodeType) : $r('app.string.noBarcode');
  }

  private barcodeOk(): boolean {
    return this.draft.barcodeType !== null && isValidFor(this.draft.barcodeValue(), this.draft.barcodeType);
  }

  @Builder
  label(text: ResourceStr) {
    Text(text)
      .fontSize(Type.caption)
      .fontColor(AppColors.textSecondary)
      .padding({ left: Space.xs })
  }

  build() {
    Column({ space: Space.l }) {
      Row({ space: Space.m }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          if (this.draft.icon !== null) {
            Image(this.draft.icon)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .backgroundColor(foregroundColorOf(this.headerColor()))
              .borderRadius(Radius.m)
          } else {
            Text(tileLetter(this.draft.store))
              .width('100%')
              .height('100%')
              .textAlign(TextAlign.Center)
              .fontSize(Type.title)
              .fontWeight(FontWeight.Bold)
              .fontColor(foregroundColorOf(this.headerColor()))
              .backgroundColor(colorString(this.headerColor()))
              .borderRadius(Radius.m)
          }
          SymbolGlyph(Icons.edit)
            .fontSize(Type.caption)
            .fontColor([AppColors.onBrand])
            .padding(Space.xs)
            .backgroundColor(AppColors.brand)
            .borderRadius(Radius.pill)
        }
        .id('thumbnail')
        .width(Size.row)
        .height(Size.row)
        .clip(true)
        .accessibilityText($r('app.string.setIcon'))
        .onClick(() => { this.onThumbnail(); })
        TextField({
          label: $r('app.string.storeName'), text: this.draft.store, eid: 'store_name_input',
          error: this.draft.storeError ? $r('app.string.field_must_not_be_empty') : '', errorId: 'store_name_error',
          onChange: (v: string) => {
            this.draft.store = v;
            this.draft.storeError = false;
            this.draft.touch();
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      TextField({
        label: $r('app.string.cardId'), text: this.draft.cardId, eid: 'card_id_field',
        error: this.draft.cardIdError ? $r('app.string.field_must_not_be_empty') : '', errorId: 'card_id_error',
        onChange: (v: string) => {
          this.draft.cardId = v;
          this.draft.cardIdError = false;
          this.draft.touch();
        }
      })

      Row({ space: Space.m }) {
        Column({ space: Space.xs }) {
          this.label($r('app.string.barcodeId'))
          Select(this.idOptions())
            .id('barcode_id_select')
            .value(this.idLabel())
            .selected(this.draft.barcodeId === null ? 0 : -1)
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              if (index === 0) {
                this.draft.barcodeId = null;
                this.draft.touch();
              } else {
                this.onSetBarcodeId();
              }
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Column({ space: Space.xs }) {
          this.label($r('app.string.barcodeType'))
          Select(this.typeOptions())
            .id('barcode_type_select')
            .value(this.typeLabel())
            .selected(this.draft.barcodeType === null ? 0 : BARCODE_FORMATS.indexOf(this.draft.barcodeType) + 1)
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              this.draft.barcodeType = index === 0 ? null : BARCODE_FORMATS[index - 1];
              this.draft.touch();
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      if (this.draft.barcodeType !== null) {
        Column({ space: Space.xs }) {
          this.label($r('app.string.barcodeEncoding'))
          Select(ENCODINGS.map((e: string): SelectOption => ({ value: e })))
            .id('barcode_encoding_select')
            .value(this.draft.barcodeEncoding ?? ENCODINGS[0])
            .selected(Math.max(0, ENCODINGS.indexOf(this.draft.barcodeEncoding ?? ENCODINGS[0])))
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              this.draft.barcodeEncoding = ENCODINGS[index];
              this.draft.touch();
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        if (this.barcodeOk()) {
          BarcodeImage({ value: this.draft.barcodeValue(), format: this.draft.barcodeType ?? '', eid: 'barcode_preview' })
            .borderRadius(Radius.m)
            .clip(true)
        } else if (this.draft.barcodeValue().length > 0) {
          Text($r('app.string.wrongValueForBarcodeType'))
            .id('barcode_invalid')
            .width('100%')
            .fontSize(Type.secondary)
            .fontColor(AppColors.danger)
        }
      }

      SecondaryButton({ label: $r('app.string.editBarcode'), eid: 'edit_barcode', onTap: () => { this.onEditBarcode(); } })
    }
    .width('100%')
    .padding(Space.l)
  }
}
