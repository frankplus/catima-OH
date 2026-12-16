// The editor's "Options" tab: the note, the groups the card is in (a chip per group, checked when it is in it;
// hidden while there are no groups), the balance with its currency (or points), and the valid-from and
// expiry dates, each chosen with the system's date picker.
import { LengthMetrics } from '@kit.ArkUI';
import { AppColors, Radius, Size, Space, Type } from '../../theme/Theme';
import { Icons, TextField } from '../../kit/Kit';
import { formatBalanceValue, formatDate, parseBalance } from '../../common/CardFormat';
import { EditDraft } from './EditDraft';

/** The currencies offered after "Points": the ISO 4217 codes in common use. */
const CURRENCIES: string[] = [
  'EUR', 'USD', 'GBP', 'CHF', 'JPY', 'CNY', 'CAD', 'AUD', 'NZD', 'SEK', 'NOK', 'DKK', 'PLN', 'CZK', 'HUF', 'RON',
  'BGN', 'TRY', 'RUB', 'UAH', 'INR', 'IDR', 'KRW', 'HKD', 'SGD', 'TWD', 'THB', 'MYR', 'PHP', 'VND', 'BRL', 'MXN',
  'ARS', 'CLP', 'COP', 'ZAR', 'ILS', 'AED', 'SAR', 'EGP'
];

function currencySymbol(code: string): string {
  try {
    const parts = new Intl.NumberFormat(undefined, { style: 'currency', currency: code }).formatToParts(0);
    const sym = parts.find((p: Intl.NumberFormatPart) => p.type === 'currency');
    return sym !== undefined && sym.value !== code ? `${sym.value} (${code})` : code;
  } catch (e) {
    return code;
  }
}

/** A group as a filter chip: a check mark and the tinted fill while the card is in it. */
@ComponentV2
struct GroupChip {
  @Param name: string = '';
  @Param checked: boolean = false;
  @Param eid: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: Space.xs }) {
      if (this.checked) {
        SymbolGlyph(Icons.check).fontSize(Type.body).fontColor([AppColors.brand])
      }
      Text(this.name)
        .fontSize(Type.body)
        .fontColor(this.checked ? AppColors.brand : AppColors.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .id(this.eid)
    .height(Size.tap)
    .padding({ left: Space.m, right: Space.m })
    .borderRadius(Radius.s)
    .borderWidth(1)
    .borderColor(this.checked ? AppColors.brand : AppColors.divider)
    .backgroundColor(this.checked ? AppColors.brandSoft : AppColors.surface)
    .accessibilityChecked(this.checked)
    .onClick(() => { this.onTap(); })
  }
}

@ComponentV2
export struct OptionsFields {
  @Param @Require draft: EditDraft;
  /** Every group, in the order of the groups screen. */
  @Param allGroups: string[] = [];

  private currencyOptions(): SelectOption[] {
    const rm = this.getUIContext().getHostContext()!.resourceManager;
    const out: SelectOption[] = [{ value: rm.getStringByNameSync('points') }];
    for (const c of CURRENCIES) {
      out.push({ value: currencySymbol(c) });
    }
    return out;
  }

  private currencyLabel(): ResourceStr {
    return this.draft.currency === null ? $r('app.string.points') : currencySymbol(this.draft.currency);
  }

  private dateOptions(none: string, choose: string): SelectOption[] {
    const rm = this.getUIContext().getHostContext()!.resourceManager;
    return [{ value: rm.getStringByNameSync(none) }, { value: rm.getStringByNameSync(choose) }];
  }

  private pickDate(initial: number | null, onPick: (ms: number) => void): void {
    this.getUIContext().showDatePickerDialog({
      start: new Date('1970-01-01'),
      end: new Date('2100-12-31'),
      selected: new Date(initial ?? Date.now()),
      onDateAccept: (d: Date) => {
        d.setHours(0, 0, 0, 0);
        onPick(d.getTime());
      }
    });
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
      TextField({
        label: $r('app.string.note'), text: this.draft.note, eid: 'note_input',
        onChange: (v: string) => {
          this.draft.note = v;
          this.draft.touch();
        }
      })

      if (this.allGroups.length > 0) {
        Column({ space: Space.xs }) {
          this.label($r('app.string.groups'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Space.s), cross: LengthMetrics.vp(Space.s) } }) {
            ForEach(this.allGroups, (name: string, i: number) => {
              GroupChip({ name: name, checked: this.draft.inGroup(name), eid: `group_chip_${i}`, onTap: () => {
                this.draft.toggleGroup(name);
              } })
            }, (name: string, i: number) => `${i}_${name}`)
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      Row({ space: Space.m }) {
        Column({ space: Space.xs }) {
          this.label($r('app.string.currency'))
          Select(this.currencyOptions())
            .id('currency_select')
            .value(this.currencyLabel())
            .selected(this.draft.currency === null ? 0 : CURRENCIES.indexOf(this.draft.currency) + 1)
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              const value = parseBalance(this.draft.balanceText, this.draft.currency) ?? '0';
              this.draft.currency = index === 0 ? null : CURRENCIES[index - 1];
              this.draft.balanceText = formatBalanceValue(value, this.draft.currency);
              this.draft.touch();
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        TextField({
          label: $r('app.string.balance'), text: this.draft.balanceText, eid: 'balance_input',
          inputType: InputType.NUMBER_DECIMAL,
          error: this.draft.balanceError ? $r('app.string.balanceParsingFailed') : '',
          onChange: (v: string) => {
            this.draft.balanceText = v;
            this.draft.balanceError = parseBalance(v, this.draft.currency) === null;
            this.draft.touch();
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      Row({ space: Space.m }) {
        Column({ space: Space.xs }) {
          this.label($r('app.string.validFromDate'))
          Select(this.dateOptions('anyDate', 'chooseValidFromDate'))
            .id('valid_from_select')
            .value(this.draft.validFrom === null ? $r('app.string.anyDate') : formatDate(this.draft.validFrom))
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              if (index === 0) {
                this.draft.validFrom = null;
                this.draft.touch();
              } else {
                this.pickDate(this.draft.validFrom, (ms: number) => {
                  this.draft.validFrom = ms;
                  this.draft.touch();
                });
              }
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Column({ space: Space.xs }) {
          this.label($r('app.string.expiryDate'))
          Select(this.dateOptions('never', 'chooseExpiryDate'))
            .id('expiry_select')
            .value(this.draft.expiry === null ? $r('app.string.never') : formatDate(this.draft.expiry))
            .width('100%')
            .font({ size: Type.body })
            .onSelect((index: number) => {
              if (index === 0) {
                this.draft.expiry = null;
                this.draft.touch();
              } else {
                this.pickDate(this.draft.expiry, (ms: number) => {
                  this.draft.expiry = ms;
                  this.draft.touch();
                });
              }
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .padding(Space.l)
  }
}
