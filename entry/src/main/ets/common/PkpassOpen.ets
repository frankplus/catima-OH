// Opening a pass file (.pkpass / .pkpasses) as Catima does: every card it offers is read; one opens the editor
// straight away, several are offered in a chooser (PassChooser) titled as Catima's.
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { editParam } from './Nav';
import { formatBalance, hostContext } from './CardFormat';
import { PassFormatting, PassResult, parsePassFile } from '../model/Pkpass';
import { readAllFd } from '../model/importexport/FileBytes';
import { prettyName } from '../model/CatimaBarcode';
import { ContentDialog, ListRow } from '../kit/Kit';

function formatting(ctx: common.Context): PassFormatting {
  const rm = ctx.resourceManager;
  const f: PassFormatting = {
    dateTime: (ms: number) => new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' })
      .format(new Date(ms)),
    money: (value: string, currency: string) => formatBalance(ctx, String(Number(value.replace(',', '.')) || 0),
      currency),
    noBarcode: rm.getStringByNameSync('noBarcode'),
    cardWithNumber: (n: number) => rm.getStringByNameSync('cardWithNumber', n),
    cardWithNumberAndLocale: (n: number, l: string) => rm.getStringByNameSync('cardWithNumberAndLocale', n, l)
  };
  return f;
}

/** The cards in the pass file at this URI (a file the app was opened with or the user picked). */
export async function loadPassResults(ui: UIContext, uri: string): Promise<PassResult[]> {
  const file: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    return await parsePassFile(readAllFd(file.fd), formatting(hostContext(ui)));
  } finally {
    await fileIo.close(file);
  }
}

/** Opens the editor with this card (and its logo as the thumbnail), in place of the screen that asked. */
export function openPassResult(ui: UIContext, stack: NavPathStack, r: PassResult, replace: boolean): void {
  let icon = '';
  if (r.logo !== null) {
    icon = `${hostContext(ui).cacheDir}/pass_logo_${Date.now()}.png`;
    const f = fileIo.openSync(icon, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(f.fd, r.logo.buffer.slice(r.logo.byteOffset, r.logo.byteOffset + r.logo.byteLength));
    } finally {
      fileIo.closeSync(f);
    }
  }
  if (replace) {
    stack.clear(false);
  }
  stack.pushPathByName('CardEdit', editParam({
    card: JSON.stringify(r.card.toJSON()), iconImage: icon.length > 0 ? icon : undefined
  }));
}

/** What a chooser row says: "label: Barcode type (value)", as Catima lists parse results. */
export function passResultText(ui: UIContext, r: PassResult): string {
  const type = r.card.barcodeType !== null ? prettyName(r.card.barcodeType) :
    hostContext(ui).resourceManager.getStringByNameSync('noBarcode');
  const what = `${type} (${r.card.barcodeId ?? r.card.cardId})`;
  return r.label.length > 0 ? `${r.label}: ${what}` : what;
}

/** Catima's "choose one" list of the cards a file offers. */
@ComponentV2
export struct PassChooser {
  @Param results: PassResult[] = [];
  @Event onPick: (r: PassResult) => void = (r: PassResult) => {};
  @Event onClose: () => void = () => {};

  @Builder
  rows() {
    Scroll() {
      Column() {
        ForEach(this.results, (r: PassResult, i: number) => {
          ListRow({ title: passResultText(this.getUIContext(), r), eid: `pass_result_${i}`, onTap: () => {
            this.onPick(r);
          } })
        }, (r: PassResult, i: number) => `${i}_${r.label}`)
      }
    }
    .constraintSize({ maxHeight: 420 })
  }

  build() {
    ContentDialog({
      shown: this.results.length > 1,
      title: $r('app.string.multipleBarcodesFoundPleaseChooseOne'),
      eid: 'pass_chooser',
      onClose: () => { this.onClose(); },
      content: () => { this.rows(); }
    })
  }
}
