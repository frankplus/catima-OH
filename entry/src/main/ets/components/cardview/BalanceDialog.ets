// "How much did you spend or receive?": the amount typed is taken from or added to the balance.
import { AppColors, Space, Type } from '../../theme/Theme';
import { ContentDialog, SecondaryButton, TextField } from '../../kit/Kit';
import { formatBalance, hostContext, parseBalance } from '../../common/CardFormat';

@ComponentV2
export struct BalanceDialog {
  @Param shown: boolean = false;
  @Param balance: string = '0';
  @Param currency: string | null = null;
  @Local amount: string = '';
  @Event onSave: (balance: string) => void = () => {};
  @Event onClose: () => void = () => {};

  private parsed(): number | null {
    const p = parseBalance(this.amount, this.currency);
    return p === null ? null : Number(p);
  }

  private result(sign: number): string {
    const n = (Number(this.balance) || 0) + sign * (this.parsed() ?? 0);
    return parseBalance(String(Math.max(n, 0)), this.currency) ?? '0';
  }

  private text(name: string, value: string): string {
    const ctx = hostContext(this.getUIContext());
    return ctx.resourceManager.getStringByNameSync(name, formatBalance(ctx, value, this.currency));
  }

  @Builder
  content() {
    Column({ space: Space.m }) {
      Text(this.text('currentBalanceSentence', this.balance))
        .width('100%')
        .fontSize(Type.body)
        .fontColor(AppColors.textPrimary)
      TextField({
        text: this.amount, placeholder: $r('app.string.updateBalanceHint'), eid: 'balance_amount',
        inputType: InputType.NUMBER_DECIMAL,
        error: this.amount.length > 0 && this.parsed() === null ? $r('app.string.amountParsingFailed') : '',
        onChange: (v: string) => { this.amount = v; }
      })
      Row({ space: Space.s }) {
        SecondaryButton({ label: $r('app.string.spend'), eid: 'balance_spend',
          isEnabled: (this.parsed() ?? 0) !== 0, onTap: () => {
            const b = this.result(-1);
            this.amount = '';
            this.onSave(b);
          } })
          .layoutWeight(1)
        SecondaryButton({ label: $r('app.string.receive'), eid: 'balance_receive',
          isEnabled: (this.parsed() ?? 0) !== 0, onTap: () => {
            const b = this.result(1);
            this.amount = '';
            this.onSave(b);
          } })
          .layoutWeight(1)
      }
    }
    .width('100%')
  }

  build() {
    ContentDialog({
      shown: this.shown,
      title: $r('app.string.updateBalanceTitle'),
      eid: 'balance_dialog',
      onClose: () => {
        this.amount = '';
        this.onClose();
      },
      content: () => { this.content(); }
    })
  }
}
