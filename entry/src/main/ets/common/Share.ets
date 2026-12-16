// Sharing cards as Catima does: a text with a greeting and each card's link, handed to the system's share
// (the apps that take "ohos.want.action.sendData" text). Where no app takes it, the text goes to the
// clipboard, and the toast says so.
import { common, Want, wantConstant } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LoyaltyCard } from '../model/LoyaltyCard';
import { shareText } from '../model/ShareUrl';
import { errText } from './Log';

export async function shareCards(ui: UIContext, cards: LoyaltyCard[]): Promise<void> {
  const ctx = ui.getHostContext() as common.UIAbilityContext;
  const greeting = ctx.resourceManager.getStringByNameSync(cards.length === 1 ?
    'intent_import_card_from_url_share_text' : 'intent_import_card_from_url_share_multiple_text');
  const text = shareText(greeting, cards);
  const want: Want = {
    action: 'ohos.want.action.sendData',
    type: 'text/plain',
    parameters: {
      [wantConstant.Params.SHARE_ABSTRACT_KEY]: text,
      [wantConstant.Params.CONTENT_TITLE_KEY]: cards.map((c: LoyaltyCard) => c.store).join(', '),
      'ability.params.text': text
    }
  };
  try {
    await ctx.startAbility(want);
  } catch (e) {
    hilog.warn(0x0001, 'Share', 'no app takes the share, copying: %{public}s', errText(e));
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await pasteboard.getSystemPasteboard().setData(data);
    ui.getPromptAction().showToast({ message: $r('app.string.copied_to_clipboard') });
  }
}
