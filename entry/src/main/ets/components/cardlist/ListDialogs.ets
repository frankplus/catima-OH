// The insides of the card list's two dialogs, as Catima has them: Display options (a checkbox per detail a tile
// can show) and Sort by (one order of five, and whether it is reversed). The page holds the values and the dialog.
import { AppColors, Size, Space, Type } from '../../theme/Theme';
import { CardOrder } from '../../model/CardDb';

export const SORT_ORDERS: CardOrder[] = [
  CardOrder.Alpha, CardOrder.LastAdded, CardOrder.LastUsed, CardOrder.ValidFrom, CardOrder.Expiry
];

const DISPLAY_LABELS: Resource[] = [
  $r('app.string.show_name_below_image_thumbnail'), $r('app.string.show_note'), $r('app.string.show_card_id'),
  $r('app.string.show_balance'), $r('app.string.show_validity'), $r('app.string.show_archived_cards')
];

const SORT_LABELS: Resource[] = [
  $r('app.string.sort_by_name'), $r('app.string.sort_by_most_recently_added'),
  $r('app.string.sort_by_most_recently_used'), $r('app.string.sort_by_valid_from'), $r('app.string.sort_by_expiry')
];

/** One checkbox per display option, in DisplayOption order; a tap flips it at once, as in Catima. */
@ComponentV2
export struct DisplayOptionsContent {
  @Param values: boolean[] = [];
  @Event onToggle: (index: number, value: boolean) => void = (index: number, value: boolean) => {};

  build() {
    Column() {
      ForEach(DISPLAY_LABELS, (label: Resource, i: number) => {
        CheckRow({ label: label, checked: this.values[i] ?? false, eid: `display_option_${i}`, onChange: (v: boolean) => {
          this.onToggle(i, v);
        } })
      }, (label: Resource, i: number) => `${i}_${this.values[i]}`)
    }
    .width('100%')
  }
}

/** The five orders as radio rows and the "in reversed order" checkbox. */
@ComponentV2
export struct SortContent {
  @Param order: CardOrder = CardOrder.Alpha;
  @Param descending: boolean = false;
  @Event onOrder: (order: CardOrder) => void = (order: CardOrder) => {};
  @Event onDescending: (v: boolean) => void = (v: boolean) => {};

  build() {
    Column() {
      ForEach(SORT_ORDERS, (o: CardOrder, i: number) => {
        Row({ space: Space.m }) {
          Radio({ value: o, group: 'sort_order' })
            .checked(this.order === o)
            .onChange((on: boolean) => {
              if (on) {
                this.onOrder(o);
              }
            })
          Text(SORT_LABELS[i])
            .fontSize(Type.body)
            .fontColor(AppColors.textPrimary)
            .layoutWeight(1)
        }
        .id(`sort_option_${i}`)
        .width('100%')
        .constraintSize({ minHeight: Size.tap })
        .onClick(() => { this.onOrder(o); })
      }, (o: CardOrder, i: number) => `${i}_${o}_${this.order === o}`)
      CheckRow({ label: $r('app.string.reverse'), checked: this.descending, eid: 'sort_reverse', onChange: (v: boolean) => {
        this.onDescending(v);
      } })
    }
    .width('100%')
  }
}

@ComponentV2
struct CheckRow {
  @Param label: ResourceStr = '';
  @Param checked: boolean = false;
  @Param eid: string = '';
  @Event onChange: (v: boolean) => void = (v: boolean) => {};

  build() {
    Row({ space: Space.m }) {
      Checkbox()
        .select(this.checked)
        .selectedColor(AppColors.brand)
        .onChange((v: boolean) => {
          if (v !== this.checked) {
            this.onChange(v);
          }
        })
      Text(this.label)
        .fontSize(Type.body)
        .fontColor(AppColors.textPrimary)
        .layoutWeight(1)
    }
    .id(this.eid)
    .width('100%')
    .constraintSize({ minHeight: Size.tap })
    .onClick(() => { this.onChange(!this.checked); })
  }
}
