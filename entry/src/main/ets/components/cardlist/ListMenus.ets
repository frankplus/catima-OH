// The card list's two menus: the overflow menu of the app bar (Groups, Import/export, Settings, About) and the
// menu of the selection (share, star, archive, duplicate, delete, each offered when it applies).

/** onPick gets the screen to open. */
@ComponentV2
export struct OverflowMenu {
  @Event onPick: (screen: string) => void = (screen: string) => {};

  build() {
    Menu() {
      MenuItem({ content: $r('app.string.groups') }).id('menu_groups').onClick(() => { this.onPick('ManageGroups'); })
      MenuItem({ content: $r('app.string.importExport') }).id('menu_import_export').onClick(() => {
        this.onPick('ImportExport');
      })
      MenuItem({ content: $r('app.string.settings') }).id('menu_settings').onClick(() => { this.onPick('Settings'); })
      MenuItem({ content: $r('app.string.about') }).id('menu_about').onClick(() => { this.onPick('About'); })
    }
  }
}

/** onPick gets the action: share, star, unstar, archive, unarchive, duplicate or delete. */
@ComponentV2
export struct SelectionMenu {
  @Param single: boolean = false;
  @Param anyStarred: boolean = false;
  @Param anyUnstarred: boolean = false;
  @Param anyArchived: boolean = false;
  @Param anyUnarchived: boolean = false;
  @Event onPick: (action: string) => void = (action: string) => {};

  build() {
    Menu() {
      MenuItem({ content: $r('app.string.share') }).id('menu_share').onClick(() => { this.onPick('share'); })
      if (this.anyUnstarred) {
        MenuItem({ content: $r('app.string.star') }).id('menu_star').onClick(() => { this.onPick('star'); })
      }
      if (this.anyStarred) {
        MenuItem({ content: $r('app.string.unstar') }).id('menu_unstar').onClick(() => { this.onPick('unstar'); })
      }
      if (this.anyUnarchived) {
        MenuItem({ content: $r('app.string.archive') }).id('menu_archive').onClick(() => { this.onPick('archive'); })
      }
      if (this.anyArchived) {
        MenuItem({ content: $r('app.string.unarchive') }).id('menu_unarchive').onClick(() => { this.onPick('unarchive'); })
      }
      if (this.single) {
        MenuItem({ content: $r('app.string.duplicateCard') }).id('menu_duplicate').onClick(() => {
          this.onPick('duplicate');
        })
      }
      MenuItem({ content: $r('app.string.delete') }).id('menu_delete').onClick(() => { this.onPick('delete'); })
    }
  }
}
