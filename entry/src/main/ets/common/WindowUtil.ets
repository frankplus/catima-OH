// What the card view does to the window while a card is shown: full brightness for scanners, the screen kept
// on, and both undone when the card is left.
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errText } from '../common/Log';

async function mainWindow(ctx: common.UIAbilityContext): Promise<window.Window | null> {
  try {
    return await window.getLastWindow(ctx);
  } catch (e) {
    hilog.warn(0x0001, 'WindowUtil', 'no window: %{public}s', errText(e));
    return null;
  }
}

/** brightness: 1 for full, -1 to give it back to the system. */
export async function setCardWindowMode(ctx: common.UIAbilityContext, bright: boolean, keepOn: boolean): Promise<void> {
  const win = await mainWindow(ctx);
  if (win === null) {
    return;
  }
  try {
    await win.setWindowBrightness(bright ? 1 : -1);
  } catch (e) {
    hilog.warn(0x0001, 'WindowUtil', 'brightness: %{public}s', errText(e));
  }
  try {
    await win.setWindowKeepScreenOn(keepOn);
  } catch (e) {
    hilog.warn(0x0001, 'WindowUtil', 'keep screen on: %{public}s', errText(e));
  }
}
