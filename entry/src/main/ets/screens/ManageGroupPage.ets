// Screen "ManageGroup": One group: its name, which can be changed, and every card with a check box saying whether it is in the group. The save button stores both; leaving with changes asks first.
// Keep the root id 'page_ManageGroup', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Space } from '../theme/Theme';
import { AppBar, ConfirmDialog, Fab, Icons, TextField } from '../kit/Kit';
import { headerColorOf, hostContext } from '../common/CardFormat';
import { errText } from '../common/Log';
import { CardDb, CardQuery } from '../model/CardDb';
import { Group, LoyaltyCard } from '../model/LoyaltyCard';
import { CardTile } from '../components/cardlist/CardTile';

@ComponentV2
export struct ManageGroupPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local routeParam: string = '';
  @Local name: string = '';
  @Local nameError: ResourceStr = '';
  @Local cards: LoyaltyCard[] = [];
  @Local members: number[] = [];
  @Local leaveShown: boolean = false;
  private originalMembers: number[] = [];

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async load(): Promise<void> {
    try {
      const db = CardDb.getInstance();
      await db.init(hostContext(this.getUIContext()));
      this.cards = await db.getCards(new CardQuery());
      this.members = await db.getGroupCardIds(this.routeParam);
      this.originalMembers = this.members.slice();
    } catch (e) {
      hilog.error(0x0001, 'Group', 'load failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
  }

  private changed(): boolean {
    const a = this.members.slice().sort((x: number, y: number) => x - y).join();
    const b = this.originalMembers.slice().sort((x: number, y: number) => x - y).join();
    return this.name.trim() !== this.routeParam || a !== b;
  }

  private leave(): boolean {
    if (this.changed()) {
      this.leaveShown = true;
      return true;
    }
    this.pathStack.pop();
    return true;
  }

  private toggle(id: number): void {
    this.members = this.members.includes(id) ? this.members.filter((x: number) => x !== id) :
      this.members.concat([id]);
  }

  private async save(): Promise<void> {
    const n = this.name.trim();
    const db = CardDb.getInstance();
    try {
      if (n.length === 0) {
        this.nameError = $r('app.string.group_name_is_empty');
        return;
      }
      if (n !== this.routeParam) {
        const groups = await db.getGroups();
        if (groups.some((g: Group) => g.name === n)) {
          this.nameError = $r('app.string.group_name_already_in_use');
          return;
        }
        await db.renameGroup(this.routeParam, n);
      }
      await db.setGroupCards(n, this.members);
      this.toast($r('app.string.group_updated'));
      this.pathStack.pop();
    } catch (e) {
      hilog.error(0x0001, 'Group', 'save failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({
            title: hostContext(this.getUIContext()).resourceManager.getStringByNameSync('editGroup', this.routeParam),
            onBack: () => { this.leave(); }
          })
          Column() {
            TextField({
              text: this.name, placeholder: $r('app.string.storeName'), eid: 'group_name_input', error: this.nameError,
              onChange: (v: string) => {
                this.name = v;
                this.nameError = '';
              }
            })
          }
          .padding({ left: Space.l, right: Space.l, top: Space.s, bottom: Space.s })

          if (this.cards.length === 0) {
            Column() {
              Text($r('app.string.noGiftCardsGroup'))
                .fontColor(AppColors.textSecondary)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            List({ space: Space.s }) {
              Repeat<LoyaltyCard>(this.cards)
                .each((ri: RepeatItem<LoyaltyCard>) => {
                  ListItem() {
                    CardTile({
                      index: ri.index,
                      store: ri.item.store,
                      note: ri.item.note,
                      cardId: ri.item.cardId,
                      balance: ri.item.balance,
                      balanceType: ri.item.balanceType,
                      validFrom: ri.item.validFrom,
                      expiry: ri.item.expiry,
                      headerColor: headerColorOf(ri.item),
                      starred: ri.item.isStarred(),
                      archived: ri.item.isArchived(),
                      selected: this.members.includes(ri.item.id),
                      onTap: () => { this.toggle(ri.item.id); },
                      onLongPress: () => { this.toggle(ri.item.id); }
                    })
                  }
                })
                .key((c: LoyaltyCard) => `${c.id}_${this.members.includes(c.id)}`)
            }
            .id('group_cards')
            .lanes(2, Space.s)
            .width('100%')
            .layoutWeight(1)
            .padding({ left: Space.s, right: Space.s })
            .contentEndOffset(96)
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .height('100%')

        Fab({ symbol: Icons.save, label: $r('app.string.save'), eid: 'save_group', onTap: () => { this.save(); } })
        ConfirmDialog({
          shown: this.leaveShown,
          title: $r('app.string.leaveWithoutSaveTitle'),
          message: $r('app.string.leaveWithoutSaveConfirmation'),
          confirmLabel: $r('app.string.confirm'),
          cancelLabel: $r('app.string.cancel'),
          onConfirm: () => {
            this.leaveShown = false;
            this.pathStack.pop();
          },
          onCancel: () => { this.leaveShown = false; }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_ManageGroup')
    .onReady((ctx: NavDestinationContext) => {
      this.routeParam = (ctx.pathInfo.param as string) ?? '';
      this.name = this.routeParam;
      this.load();
    })
    .onBackPressed(() => this.leave())
  }
}
