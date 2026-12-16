// Parts of the card list: the search bar that replaces the app bar, the welcome shown before the first card,
// and the group tabs (All, then each group) above the grid.
import { AppColors, Size, Space, Type } from '../../theme/Theme';
import { IconButton, Icons } from '../../kit/Kit';
import { Group } from '../../model/LoyaltyCard';

/** Back closes the search; the text filters as it is typed; the cross clears it. */
@ComponentV2
export struct SearchBar {
  @Param search: string = '';
  @Event onSearch: (v: string) => void = (v: string) => {};
  @Event onClose: () => void = () => {};

  build() {
    Row({ space: Space.xs }) {
      IconButton({ symbol: Icons.back, label: $r('app.string.kit_back'), eid: 'search_close', onTap: () => {
        this.onClose();
      } })
      Row({ space: Space.s }) {
        SymbolGlyph(Icons.search).fontSize(Size.icon).fontColor([AppColors.iconSecondary])
        TextInput({ text: this.search, placeholder: $r('app.string.action_search') })
          .id('search_input')
          .layoutWeight(1)
          .fontSize(Type.body)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .defaultFocus(true)
          .onChange((v: string) => { this.onSearch(v); })
        if (this.search.length > 0) {
          IconButton({ symbol: Icons.close, label: $r('app.string.port_clear'), eid: 'search_clear', onTap: () => {
            this.onSearch('');
          } })
        }
      }
      .layoutWeight(1)
      .height(Size.tap + Space.s)
      .padding({ left: Space.m, right: Space.xs })
      .borderRadius(Size.tap)
      .backgroundColor(AppColors.field)
    }
    .width('100%')
    .height(Size.appBar)
    .padding({ left: Space.s, right: Space.s })
  }
}

/** Catima's welcome: the cat, "Welcome to Catima" and how to add a first card. */
@ComponentV2
export struct WelcomeView {
  build() {
    Column({ space: Space.l }) {
      Image($r('app.media.welcome_cat'))
        .width(150)
        .height(150)
        .objectFit(ImageFit.Contain)
        .accessibilityText($r('app.string.app_name'))
      Text($r('app.string.welcome'))
        .id('empty_state')
        .fontSize(Type.display)
        .fontColor(AppColors.textPrimary)
        .textAlign(TextAlign.Center)
      Text($r('app.string.noGiftCards'))
        .fontSize(Type.body)
        .fontColor(AppColors.textPrimary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding({ left: Space.l, right: Space.l, bottom: 120 })
    .justifyContent(FlexAlign.Center)
  }
}

/** The tab bar of groups: All (group_tab_0), then the groups in their order; the open one underlined. */
@ComponentV2
export struct GroupTabs {
  @Param groups: Group[] = [];
  /** The open group's name; '' is All. */
  @Param active: string = '';
  @Event onSelect: (name: string) => void = (name: string) => {};

  build() {
    Scroll() {
      Row() {
        GroupTab({ label: $r('app.string.all'), active: this.active.length === 0, eid: 'group_tab_0',
          onTap: () => { this.onSelect(''); } })
        ForEach(this.groups, (g: Group, i: number) => {
          GroupTab({ label: g.name, active: this.active === g.name, eid: `group_tab_${i + 1}`,
            onTap: () => { this.onSelect(g.name); } })
        }, (g: Group, i: number) => `${i}_${g.name}_${this.active === g.name}`)
      }
    }
    .id('group_tabs')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .align(Alignment.Start)
  }
}


/** A tab of the group bar: the name, underlined in the accent while open. */
@ComponentV2
struct GroupTab {
  @Param label: ResourceStr = '';
  @Param active: boolean = false;
  @Param eid: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Text(this.label)
      .id(this.eid)
      .height(Size.tap)
      .padding({ left: Space.l, right: Space.l })
      .fontSize(Type.body)
      .fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.active ? AppColors.brand : AppColors.textSecondary)
      .maxLines(1)
      .border({ width: { bottom: 2 }, color: { bottom: this.active ? AppColors.brand : Color.Transparent } })
      .accessibilitySelected(this.active)
      .onClick(() => { this.onTap(); })
  }
}
