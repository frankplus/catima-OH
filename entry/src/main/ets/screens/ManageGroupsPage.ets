// Screen "ManageGroups": The groups cards can be sorted into, in the order their tabs have on the card list: each row with its name, how many cards it holds, move up, move down, edit and delete. The + button asks for a new group's name. Without a group, a text says what groups are for.
// Keep the root id 'page_ManageGroups', the pathStack consumer and this frame (Stack > Column > AppBar, then
// the content): the factory's walker and the navigation host rely on them. A floating button and the kit's
// overlay parts (ConfirmDialog, ContentDialog, BottomSheet, NavDrawer) go last in the Stack.
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, Space, Type } from '../theme/Theme';
import { AppBar, ConfirmDialog, ContentDialog, Fab, IconButton, Icons, TextField } from '../kit/Kit';
import { hostContext } from '../common/CardFormat';
import { CardDb } from '../model/CardDb';
import { Group } from '../model/LoyaltyCard';
import { errText } from '../common/Log';

/** A group as the list shows it: its name and how many cards are in it. */
@ObservedV2
class GroupEntry {
  @Trace name: string = '';
  @Trace count: number = 0;

  constructor(name: string, count: number) {
    this.name = name;
    this.count = count;
  }
}

@ComponentV2
export struct ManageGroupsPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Local groups: GroupEntry[] = [];
  @Local loaded: boolean = false;
  @Local addShown: boolean = false;
  @Local newName: string = '';
  @Local nameError: ResourceStr = '';
  @Local deleting: string = '';

  private toast(msg: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async load(): Promise<void> {
    try {
      const db = CardDb.getInstance();
      await db.init(hostContext(this.getUIContext()));
      const gs = await db.getGroups();
      const entries: GroupEntry[] = [];
      for (const g of gs) {
        entries.push(new GroupEntry(g.name, (await db.getGroupCardIds(g.name)).length));
      }
      this.groups = entries;
    } catch (e) {
      hilog.error(0x0001, 'Groups', 'load failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_load'));
    }
    this.loaded = true;
  }

  private validate(name: string): ResourceStr {
    const n = name.trim();
    if (n.length === 0) {
      return $r('app.string.group_name_is_empty');
    }
    if (this.groups.some((g: GroupEntry) => g.name === n)) {
      return $r('app.string.group_name_already_in_use');
    }
    return '';
  }

  private async add(): Promise<void> {
    const err = this.validate(this.newName);
    if (err !== '') {
      this.nameError = err;
      return;
    }
    this.addShown = false;
    try {
      await CardDb.getInstance().addGroup(this.newName.trim());
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'Groups', 'add failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async move(index: number, by: number): Promise<void> {
    const to = index + by;
    if (to < 0 || to >= this.groups.length) {
      return;
    }
    const names = this.groups.map((g: GroupEntry) => g.name);
    const moved = names[index];
    names[index] = names[to];
    names[to] = moved;
    try {
      await CardDb.getInstance().reorderGroups(names);
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'Groups', 'reorder failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  private async remove(): Promise<void> {
    const name = this.deleting;
    this.deleting = '';
    try {
      await CardDb.getInstance().deleteGroup(name);
      await this.load();
    } catch (e) {
      hilog.error(0x0001, 'Groups', 'delete failed: %{public}s', errText(e));
      this.toast($r('app.string.port_error_save'));
    }
  }

  @Builder
  addContent() {
    TextField({
      text: this.newName, placeholder: $r('app.string.enter_group_name'), eid: 'group_name_dialog_input',
      error: this.nameError,
      onChange: (v: string) => {
        this.newName = v;
        this.nameError = '';
      }
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          AppBar({ title: $r('app.string.groups'), onBack: () => { this.pathStack.pop(); } })
          if (this.loaded && this.groups.length === 0) {
            Column() {
              Text($r('app.string.noGroups'))
                .id('no_groups')
                .fontSize(Type.body)
                .fontColor(AppColors.textSecondary)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .layoutWeight(1)
            .padding(Space.xl)
            .justifyContent(FlexAlign.Center)
          } else {
            List() {
              ForEach(this.groups, (g: GroupEntry, i: number) => {
                ListItem() {
                  GroupRow({
                    index: i, name: g.name, count: g.count, last: i === this.groups.length - 1,
                    onUp: () => { this.move(i, -1); },
                    onDown: () => { this.move(i, 1); },
                    onEdit: () => { this.pathStack.pushPathByName('ManageGroup', g.name); },
                    onDelete: () => { this.deleting = g.name; }
                  })
                }
              }, (g: GroupEntry, i: number) => `${i}_${g.name}_${g.count}_${this.groups.length}`)
            }
            .id('group_list')
            .width('100%')
            .layoutWeight(1)
            .contentEndOffset(96)
            .divider({ strokeWidth: 1, color: AppColors.divider })
          }
        }
        .width('100%')
        .height('100%')

        Fab({ symbol: Icons.add, label: $r('app.string.action_add'), eid: 'add_group', onTap: () => {
          this.newName = '';
          this.nameError = '';
          this.addShown = true;
        } })
        ContentDialog({
          shown: this.addShown,
          title: $r('app.string.enter_group_name'),
          confirmLabel: $r('app.string.ok'),
          eid: 'add_group_dialog',
          onConfirm: () => { this.add(); },
          onClose: () => { this.addShown = false; },
          content: () => { this.addContent(); }
        })
        ConfirmDialog({
          shown: this.deleting.length > 0,
          title: $r('app.string.deleteConfirmationGroup'),
          message: this.deleting,
          confirmLabel: $r('app.string.ok'),
          cancelLabel: $r('app.string.cancel'),
          destructive: true,
          onConfirm: () => { this.remove(); },
          onCancel: () => { this.deleting = ''; }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)
    }
    .hideTitleBar(true)
    .id('page_ManageGroups')
    .onShown(() => { this.load(); })
  }
}

/** One group: name and card count, then move up, move down, edit, delete. */
@ComponentV2
struct GroupRow {
  @Param index: number = 0;
  @Param name: string = '';
  @Param count: number = 0;
  @Param last: boolean = false;
  @Event onUp: () => void = () => {};
  @Event onDown: () => void = () => {};
  @Event onEdit: () => void = () => {};
  @Event onDelete: () => void = () => {};

  build() {
    Row() {
      Column({ space: Space.xs }) {
        Text(this.name)
          .fontSize(Type.body)
          .fontColor(AppColors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(hostContext(this.getUIContext()).resourceManager.getIntPluralStringByNameSync('groupCardCount', this.count,
          this.count))
          .id(`group_count_${this.index}`)
          .fontSize(Type.secondary)
          .fontColor(AppColors.textSecondary)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      IconButton({ symbol: Icons.chevronUp, label: $r('app.string.moveUp'), eid: `group_up_${this.index}`,
        onTap: () => { this.onUp(); } })
      IconButton({ symbol: Icons.chevronDown, label: $r('app.string.moveDown'), eid: `group_down_${this.index}`,
        onTap: () => { this.onDown(); } })
      IconButton({ symbol: Icons.edit, label: $r('app.string.edit'), eid: `group_edit_${this.index}`,
        onTap: () => { this.onEdit(); } })
      IconButton({ symbol: Icons.delete, label: $r('app.string.delete'), eid: `group_delete_${this.index}`,
        onTap: () => { this.onDelete(); } })
    }
    .id(`group_row_${this.index}`)
    .width('100%')
    .padding({ left: Space.l, right: Space.s, top: Space.s, bottom: Space.s })
  }
}
