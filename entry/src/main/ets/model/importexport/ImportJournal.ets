// What an import has changed so far, to undo it when the import fails half way. Catima runs an import in
// one database transaction; CardDb has none to offer, so the importers record each change here and
// ImportExport.importFrom rolls them back on failure, leaving the cards, groups and pictures as they were.
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errText } from '../../common/Log';
import { CardDb } from '../CardDb';
import { readImageFile, writeImageFile } from '../CardImages';

const TAG = 'ImportJournal';

export class ImportJournal {
  private insertedCards: number[] = [];
  private addedGroups: string[] = [];
  private previousLinks: Map<number, string[]> = new Map<number, string[]>();
  private previousImages: Map<string, Uint8Array | null> = new Map<string, Uint8Array | null>();

  cardInserted(id: number): void {
    this.insertedCards.push(id);
  }

  groupAdded(name: string): void {
    this.addedGroups.push(name);
  }

  /** Call before changing a card's groups. */
  async linksChanging(db: CardDb, cardId: number): Promise<void> {
    if (!this.previousLinks.has(cardId) && !this.insertedCards.includes(cardId)) {
      this.previousLinks.set(cardId, await db.getCardGroups(cardId));
    }
  }

  /** Call before writing a picture file. */
  imageChanging(ctx: common.Context, fileName: string): void {
    if (!this.previousImages.has(fileName)) {
      this.previousImages.set(fileName, readImageFile(ctx, fileName));
    }
  }

  /** Undoes every recorded change; a step that fails is logged and the others still run. */
  async rollback(ctx: common.Context, db: CardDb): Promise<void> {
    for (const entry of this.previousImages.entries()) {
      try {
        writeImageFile(ctx, entry[0], entry[1]);
      } catch (e) {
        hilog.error(0x0001, TAG, 'restore image failed: %{public}s', errText(e));
      }
    }
    for (const entry of this.previousLinks.entries()) {
      try {
        await db.setCardGroups(entry[0], entry[1]);
      } catch (e) {
        hilog.error(0x0001, TAG, 'restore links failed: %{public}s', errText(e));
      }
    }
    try {
      await db.deleteCards(this.insertedCards.slice());
    } catch (e) {
      hilog.error(0x0001, TAG, 'remove cards failed: %{public}s', errText(e));
    }
    for (const g of this.addedGroups) {
      try {
        await db.deleteGroup(g);
      } catch (e) {
        hilog.error(0x0001, TAG, 'remove group failed: %{public}s', errText(e));
      }
    }
  }
}
