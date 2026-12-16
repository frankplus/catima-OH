// The text of the card view's info dialog, as LoyaltyCardViewDialogs.showInfoDialog builds it.
import { common } from '@kit.AbilityKit';
import { LoyaltyCard } from '../model/LoyaltyCard';
import { formatBalance, formatDate, hasExpired } from './CardFormat';

export function cardInfoText(ctx: common.Context, card: LoyaltyCard, groups: string[]): string {
  const rm = ctx.resourceManager;
  const parts: string[] = [];
  if (card.note.length > 0) {
    parts.push(card.note);
  }
  if (groups.length > 0) {
    parts.push(rm.getStringByNameSync('groupsList', groups.join(', ')));
  }
  if (card.hasBalance()) {
    parts.push(rm.getStringByNameSync('balanceSentence', formatBalance(ctx, card.balance, card.balanceType)));
  }
  if (card.validFrom !== null) {
    parts.push(rm.getStringByNameSync('validFromSentence', formatDate(card.validFrom)));
  }
  if (card.expiry !== null) {
    parts.push(rm.getStringByNameSync(hasExpired(card.expiry) ? 'expiryStateSentenceExpired' : 'expiryStateSentence',
      formatDate(card.expiry)));
  }
  return parts.join('\n\n');
}
