// The card database, with Catima's own schema (DBHelper.java, version 16): tables `cards`, `groups` and
// `cardsGroups`, so an exported Catima backup maps onto it column for column.
//
// Usage: `CardDb.getInstance()`; the entry ability awaits `init(context)` once before the first page.
// Every method touching storage returns a Promise that rejects when the database fails; screens catch it.
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Group, LoyaltyCard } from './LoyaltyCard';
import { errText } from '../common/Log';

const TAG = 'CardDb';

export enum CardOrder { Alpha = 'Alpha', LastAdded = 'LastAdded', LastUsed = 'LastUsed', ValidFrom = 'ValidFrom', Expiry = 'Expiry' }

export enum ArchiveFilter { All, Archived, Unarchived }

export class CardQuery {
  search: string = '';
  group: string | null = null;
  order: CardOrder = CardOrder.Alpha;
  descending: boolean = false;
  archive: ArchiveFilter = ArchiveFilter.All;
}

const CARD_COLUMNS = '_id, store, note, validfrom, expiry, balance, balancetype, cardid, barcodeid, barcodetype, ' +
  'barcodeencoding, headercolor, starstatus, lastused, zoomlevel, zoomlevelwidth, archive';

export class CardDb {
  private static instance: CardDb | null = null;
  private store: relationalStore.RdbStore | null = null;

  static getInstance(): CardDb {
    if (CardDb.instance === null) {
      CardDb.instance = new CardDb();
    }
    return CardDb.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const config: relationalStore.StoreConfig = { name: 'Catima.db', securityLevel: relationalStore.SecurityLevel.S1 };
      const db = await relationalStore.getRdbStore(context, config);
      if (db.version < 1) {
        await db.executeSql('CREATE TABLE IF NOT EXISTS groups(_id TEXT primary key, orderId INTEGER DEFAULT 0)');
        await db.executeSql('CREATE TABLE IF NOT EXISTS cards(' +
          '_id INTEGER primary key autoincrement, store TEXT not null, note TEXT not null, validfrom INTEGER, ' +
          'expiry INTEGER, balance TEXT not null DEFAULT \'0\', balancetype TEXT, cardid TEXT not null, ' +
          'barcodeid TEXT, barcodetype TEXT, barcodeencoding TEXT, headercolor INTEGER, ' +
          'starstatus INTEGER DEFAULT 0, lastused INTEGER DEFAULT 0, zoomlevel INTEGER DEFAULT 100, ' +
          'zoomlevelwidth INTEGER DEFAULT 100, archive INTEGER DEFAULT 0)');
        await db.executeSql('CREATE TABLE IF NOT EXISTS cardsGroups(cardId INTEGER, groupId TEXT, ' +
          'primary key(cardId, groupId))');
        db.version = 1;
      }
      this.store = db;
    } catch (e) {
      hilog.error(0x0001, TAG, 'open failed: %{public}s', errText(e));
    }
  }

  private db(): relationalStore.RdbStore {
    if (this.store === null) {
      throw new Error('The card database is not open');
    }
    return this.store;
  }

  private static readCard(rs: relationalStore.ResultSet): LoyaltyCard {
    const c = new LoyaltyCard();
    const num = (col: string): number | null => {
      const i = rs.getColumnIndex(col);
      return rs.isColumnNull(i) ? null : rs.getLong(i);
    };
    const str = (col: string): string | null => {
      const i = rs.getColumnIndex(col);
      return rs.isColumnNull(i) ? null : rs.getString(i);
    };
    c.id = num('_id') ?? -1;
    c.store = str('store') ?? '';
    c.note = str('note') ?? '';
    c.validFrom = num('validfrom');
    c.expiry = num('expiry');
    c.balance = str('balance') ?? '0';
    c.balanceType = str('balancetype');
    c.cardId = str('cardid') ?? '';
    c.barcodeId = str('barcodeid');
    c.barcodeType = str('barcodetype');
    c.barcodeEncoding = str('barcodeencoding');
    c.headerColor = num('headercolor');
    c.starStatus = num('starstatus') ?? 0;
    c.lastUsed = num('lastused') ?? 0;
    c.zoomLevel = num('zoomlevel') ?? 100;
    c.zoomLevelWidth = num('zoomlevelwidth') ?? 100;
    c.archiveStatus = num('archive') ?? 0;
    return c;
  }

  private static values(c: LoyaltyCard): relationalStore.ValuesBucket {
    return {
      store: c.store, note: c.note, validfrom: c.validFrom, expiry: c.expiry, balance: c.balance,
      balancetype: c.balanceType, cardid: c.cardId, barcodeid: c.barcodeId, barcodetype: c.barcodeType,
      barcodeencoding: c.barcodeEncoding, headercolor: c.headerColor, starstatus: c.starStatus,
      lastused: c.lastUsed, zoomlevel: c.zoomLevel, zoomlevelwidth: c.zoomLevelWidth, archive: c.archiveStatus
    };
  }

  private async queryCards(sql: string, args: relationalStore.ValueType[]): Promise<LoyaltyCard[]> {
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.db().querySql(sql, args);
      const out: LoyaltyCard[] = [];
      while (rs.goToNextRow()) {
        out.push(CardDb.readCard(rs));
      }
      return out;
    } catch (e) {
      hilog.error(0x0001, TAG, 'query failed: %{public}s', errText(e));
      throw e as Error;
    } finally {
      rs?.close();
    }
  }

  /**
   * The cards matching the query, in Catima's order: unarchived first, then starred, then the order field
   * (empty values last), then the name. The search matches the start of a word of the name or the note.
   */
  async getCards(q: CardQuery): Promise<LoyaltyCard[]> {
    const where: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (const word of q.search.trim().split(/\s+/).filter((w: string) => w.length > 0)) {
      where.push('(\' \' || store || \' \' || note) LIKE ? ESCAPE \'\\\'');
      args.push('% ' + word.replace(/[\\%_]/g, (m: string) => '\\' + m) + '%');
    }
    if (q.group !== null) {
      where.push('_id IN (SELECT cardId FROM cardsGroups WHERE groupId = ?)');
      args.push(q.group);
    }
    if (q.archive !== ArchiveFilter.All) {
      where.push('archive = ' + (q.archive === ArchiveFilter.Archived ? '1' : '0'));
    }
    const field = CardDb.orderField(q.order);
    let desc = q.descending;
    if (q.order === CardOrder.LastAdded || q.order === CardOrder.LastUsed) {
      desc = !desc; // most recent first by default, as in the original
    }
    const sql = `SELECT ${CARD_COLUMNS} FROM cards` + (where.length > 0 ? ' WHERE ' + where.join(' AND ') : '') +
      ` ORDER BY archive ASC, starstatus DESC, (CASE WHEN ${field} IS NULL THEN 1 ELSE 0 END), ` +
      `${field} COLLATE NOCASE ${desc ? 'DESC' : 'ASC'}, store COLLATE NOCASE ASC`;
    return this.queryCards(sql, args);
  }

  private static orderField(order: CardOrder): string {
    switch (order) {
      case CardOrder.LastAdded: return '_id';
      case CardOrder.LastUsed: return 'lastused';
      case CardOrder.ValidFrom: return 'validfrom';
      case CardOrder.Expiry: return 'expiry';
      default: return 'store';
    }
  }

  async getCard(id: number): Promise<LoyaltyCard | null> {
    const list = await this.queryCards(`SELECT ${CARD_COLUMNS} FROM cards WHERE _id = ?`, [id]);
    return list.length > 0 ? list[0] : null;
  }

  async countCards(): Promise<number> {
    return (await this.queryCards(`SELECT ${CARD_COLUMNS} FROM cards`, [])).length;
  }

  /** Inserts the card and returns its new id. */
  async insertCard(c: LoyaltyCard): Promise<number> {
    try {
      const v = CardDb.values(c);
      if (c.id >= 0) {
        v['_id'] = c.id;
      }
      return await this.db().insert('cards', v);
    } catch (e) {
      hilog.error(0x0001, TAG, 'insert failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async updateCard(c: LoyaltyCard): Promise<void> {
    await this.update(c.id, CardDb.values(c));
  }

  private async update(id: number, v: relationalStore.ValuesBucket): Promise<void> {
    try {
      const p = new relationalStore.RdbPredicates('cards');
      p.equalTo('_id', id);
      await this.db().update(v, p);
    } catch (e) {
      hilog.error(0x0001, TAG, 'update failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async setStarred(ids: number[], starred: boolean): Promise<void> {
    for (const id of ids) {
      await this.update(id, { starstatus: starred ? 1 : 0 });
    }
  }

  async setArchived(ids: number[], archived: boolean): Promise<void> {
    for (const id of ids) {
      await this.update(id, { archive: archived ? 1 : 0 });
    }
  }

  async markUsed(id: number): Promise<void> {
    await this.update(id, { lastused: Math.floor(Date.now() / 1000) });
  }

  async setBalance(id: number, balance: string): Promise<void> {
    await this.update(id, { balance: balance });
  }

  async setZoom(id: number, zoom: number, zoomWidth: number): Promise<void> {
    await this.update(id, { zoomlevel: zoom, zoomlevelwidth: zoomWidth });
  }

  async deleteCards(ids: number[]): Promise<void> {
    try {
      for (const id of ids) {
        await this.db().executeSql('DELETE FROM cardsGroups WHERE cardId = ?', [id]);
        await this.db().executeSql('DELETE FROM cards WHERE _id = ?', [id]);
      }
    } catch (e) {
      hilog.error(0x0001, TAG, 'delete failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async deleteAll(): Promise<void> {
    try {
      await this.db().executeSql('DELETE FROM cardsGroups');
      await this.db().executeSql('DELETE FROM cards');
      await this.db().executeSql('DELETE FROM groups');
    } catch (e) {
      hilog.error(0x0001, TAG, 'delete all failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  // Groups

  async getGroups(): Promise<Group[]> {
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.db().querySql('SELECT _id, orderId FROM groups ORDER BY orderId ASC, _id COLLATE NOCASE ASC');
      const out: Group[] = [];
      while (rs.goToNextRow()) {
        out.push(new Group(rs.getString(0), rs.getLong(1)));
      }
      return out;
    } catch (e) {
      hilog.error(0x0001, TAG, 'groups failed: %{public}s', errText(e));
      throw e as Error;
    } finally {
      rs?.close();
    }
  }

  async addGroup(name: string): Promise<void> {
    const groups = await this.getGroups();
    try {
      await this.db().insert('groups', { _id: name, orderId: groups.length });
    } catch (e) {
      hilog.error(0x0001, TAG, 'add group failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async renameGroup(oldName: string, newName: string): Promise<void> {
    const db = this.db();
    try {
      db.beginTransaction();
      await db.executeSql('UPDATE groups SET _id = ? WHERE _id = ?', [newName, oldName]);
      await db.executeSql('UPDATE cardsGroups SET groupId = ? WHERE groupId = ?', [newName, oldName]);
      db.commit();
    } catch (e) {
      db.rollBack();
      hilog.error(0x0001, TAG, 'rename group failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async deleteGroup(name: string): Promise<void> {
    try {
      await this.db().executeSql('DELETE FROM cardsGroups WHERE groupId = ?', [name]);
      await this.db().executeSql('DELETE FROM groups WHERE _id = ?', [name]);
      await this.reorderGroups((await this.getGroups()).map((g: Group) => g.name));
    } catch (e) {
      hilog.error(0x0001, TAG, 'delete group failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async reorderGroups(names: string[]): Promise<void> {
    try {
      for (let i = 0; i < names.length; i++) {
        await this.db().executeSql('UPDATE groups SET orderId = ? WHERE _id = ?', [i, names[i]]);
      }
    } catch (e) {
      hilog.error(0x0001, TAG, 'reorder groups failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async getCardGroups(cardId: number): Promise<string[]> {
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.db().querySql('SELECT groupId FROM cardsGroups WHERE cardId = ? ORDER BY groupId', [cardId]);
      const out: string[] = [];
      while (rs.goToNextRow()) {
        out.push(rs.getString(0));
      }
      return out;
    } catch (e) {
      hilog.error(0x0001, TAG, 'card groups failed: %{public}s', errText(e));
      throw e as Error;
    } finally {
      rs?.close();
    }
  }

  async setCardGroups(cardId: number, groups: string[]): Promise<void> {
    try {
      await this.db().executeSql('DELETE FROM cardsGroups WHERE cardId = ?', [cardId]);
      for (const g of groups) {
        await this.db().insert('cardsGroups', { cardId: cardId, groupId: g });
      }
    } catch (e) {
      hilog.error(0x0001, TAG, 'set card groups failed: %{public}s', errText(e));
      throw e as Error;
    }
  }

  async getGroupCardIds(group: string): Promise<number[]> {
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.db().querySql('SELECT cardId FROM cardsGroups WHERE groupId = ?', [group]);
      const out: number[] = [];
      while (rs.goToNextRow()) {
        out.push(rs.getLong(0));
      }
      return out;
    } catch (e) {
      hilog.error(0x0001, TAG, 'group cards failed: %{public}s', errText(e));
      throw e as Error;
    } finally {
      rs?.close();
    }
  }

  async setGroupCards(group: string, cardIds: number[]): Promise<void> {
    try {
      await this.db().executeSql('DELETE FROM cardsGroups WHERE groupId = ?', [group]);
      for (const id of cardIds) {
        await this.db().insert('cardsGroups', { cardId: id, groupId: group });
      }
    } catch (e) {
      hilog.error(0x0001, TAG, 'set group cards failed: %{public}s', errText(e));
      throw e as Error;
    }
  }
}
