import { hilog } from '@kit.PerformanceAnalysisKit';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { ConversationSearchField } from './ConversationSearchField';

export interface ConversationItem {
  id: string;
  title: string;
  updatedAt: number;
  isDraft: boolean;
  pinned?: boolean;
}

interface ConversationGroup {
  id: string;
  label: string;
  items: ConversationItem[];
}

@Component
export struct ConversationSidebar {
  @Prop conversations: ConversationItem[] = [];
  @Prop selectedId: string = '';
  @Prop accountLabel: string = '未登录';
  @Prop avatarUrl: string = '';
  @Prop loggedIn: boolean = false;
  @Prop @Watch('loadingChanged') loading: boolean = false;
  @Prop errorText: string = '';
  @Prop hasMore: boolean = false;
  @Prop loadingMore: boolean = false;
  @Prop actionBusy: boolean = false;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  @State private query: string = '';
  @State private selecting: boolean = false;
  @State private selectedIds: string[] = [];
  @State private refreshing: boolean = false;

  onSelect: (id: string) => void = (_id: string): void => {};
  onNewConversation: () => void = (): void => {};
  onOpenAccount: () => void = (): void => {};
  onDeleteConversation: (id: string) => void = (_id: string): void => {};
  onRenameConversation: (id: string) => void = (_id: string): void => {};
  onPinConversation: (id: string, pinned: boolean) => void = (_id: string, _pinned: boolean): void => {};
  onDeleteRemoteConversation: (id: string) => void = (_id: string): void => {};
  onPinSelected: (ids: string[]) => void = (_ids: string[]): void => {};
  onDeleteSelected: (ids: string[]) => void = (_ids: string[]): void => {};
  onRefresh: () => void = (): void => {};
  onLoadMore: () => void = (): void => {};
  onOpenSearch: () => void = (): void => {};

  private toggleSelected(id: string): void {
    if (this.selectedIds.includes(id)) {
      this.selectedIds = this.selectedIds.filter((item: string) => item !== id);
    } else {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private leaveSelection(): void {
    this.selecting = false;
    this.selectedIds = [];
  }

  private enterSelection(id: string): void {
    this.selectedIds = [id];
    this.selecting = true;
  }

  private pinSelected(): void {
    const ids: string[] = [...this.selectedIds];
    this.onPinSelected(ids);
    this.leaveSelection();
  }

  private deleteSelected(): void {
    const ids: string[] = [...this.selectedIds];
    this.onDeleteSelected(ids);
    this.leaveSelection();
  }

  private loadingChanged(): void {
    if (!this.loading) {
      this.refreshing = false;
    }
  }

  private conversationGroups(): ConversationGroup[] {
    const today: Date = new Date();
    today.setHours(0, 0, 0, 0);
    const yesterday: Date = new Date(today.getTime());
    yesterday.setDate(yesterday.getDate() - 1);
    const week: Date = new Date(today.getTime());
    week.setDate(week.getDate() - 6);
    const groups: ConversationGroup[] = [
      { id: 'pinned', label: '置顶', items: [] },
      { id: 'today', label: '今天', items: [] },
      { id: 'yesterday', label: '昨天', items: [] },
      { id: 'week', label: '7 天内', items: [] },
      { id: 'earlier', label: '更早', items: [] }
    ];
    const keyword: string = this.query.trim().toLocaleLowerCase();
    const items: ConversationItem[] = this.conversations
      .filter((item: ConversationItem) => item.title.toLocaleLowerCase().includes(keyword))
      .sort((first: ConversationItem, second: ConversationItem) => second.updatedAt - first.updatedAt);
    items.forEach((item: ConversationItem): void => {
      if (item.pinned && !item.isDraft) {
        groups[0].items.push(item);
      } else if (item.updatedAt >= today.getTime()) {
        groups[1].items.push(item);
      } else if (item.updatedAt >= yesterday.getTime()) {
        groups[2].items.push(item);
      } else if (item.updatedAt >= week.getTime()) {
        groups[3].items.push(item);
      } else {
        groups[4].items.push(item);
      }
    });
    return groups.filter((group: ConversationGroup) => group.items.length > 0);
  }

  private groupKey(group: ConversationGroup): string {
    const itemsKey: string = group.items.map((item: ConversationItem): string =>
      `${item.id}:${item.updatedAt}:${item.title}:${item.isDraft}:${item.pinned}`).join('|');
    return `${group.id}:${itemsKey}`;
  }

  private refresh(): void {
    if (this.loggedIn && !this.loading && !this.loadingMore && !this.actionBusy) {
      this.onRefresh();
    } else {
      this.refreshing = false;
    }
  }

  @Builder
  private groupHeader(label: string, showSelection: boolean) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Normal)
        .fontColor($r('app.color.chat_text_tertiary'))
      Blank()
      if (showSelection && !this.selecting) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.list_bullet'))
            .fontSize(18)
            .fontColor([$r('app.color.chat_text_tertiary')])
        }
        .id('SidebarSelectionButton')
        .width(28)
        .height(28)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .responseRegion({ x: -8, y: -8, width: 44, height: 44 })
        .accessibilityText('选择对话')
        .onClick(() => {
          this.selecting = true;
          this.selectedIds = [];
        })
      }
    }
    .width('100%')
    .height(28)
    .padding({ left: 11, right: 5 })
  }

  @Builder
  private conversationMenu(id: string) {
    Menu() {
      MenuItem({ content: '删除草稿' })
        .contentFontColor($r('app.color.chat_danger'))
        .onClick((): void => this.onDeleteConversation(id))
    }
  }

  @Builder
  private nativeMenu(item: ConversationItem) {
    Menu() {
      MenuItem({
        content: '重命名',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.pencil_line'))
      })
        .onClick(() => this.onRenameConversation(item.id))
      MenuItem({
        content: item.pinned ? '取消置顶' : '置顶',
        symbolStartIcon: new SymbolGlyphModifier(item.pinned ? $r('sys.symbol.pin_slash') : $r('sys.symbol.pin'))
      })
        .onClick(() => this.onPinConversation(item.id, !item.pinned))
      MenuItem({
        content: '多选',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark_circle'))
      })
        .onClick(() => this.enterSelection(item.id))
      MenuItem({
        content: '删除',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')).fontColor([$r('app.color.chat_danger')])
      })
        .contentFontColor($r('app.color.chat_danger'))
        .onClick(() => this.onDeleteRemoteConversation(item.id))
    }
  }

  @Builder
  private moreButton(item: ConversationItem) {
    Button({ type: ButtonType.Normal }) {
      this.moreIcon()
    }
    .id(`ConversationMore-${item.id}`)
    .width(36)
    .height(44)
    .padding(0)
    .borderRadius(15)
    .backgroundColor(Color.Transparent)
    .bindMenu(this.nativeMenu(item), { placement: Placement.BottomRight, enableArrow: false })
    .accessibilityText(`${item.title}，更多操作`)
  }

  @Builder
  private conversationButton(item: ConversationItem) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        if (this.selecting) {
          Checkbox({ name: item.id, group: 'sidebar-conversations' })
            .shape(CheckBoxShape.CIRCLE)
            .select(this.selectedIds.includes(item.id))
            .width(18)
            .height(18)
            .margin(0)
            .selectedColor($r('app.color.chat_accent'))
            .unselectedColor($r('app.color.chat_border_strong'))
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }
        Text(item.title.length > 0 ? item.title : '新对话')
          .fontSize(15)
          .fontWeight(FontWeight.Normal)
          .fontColor(!this.selecting && item.id === this.selectedId ? $r('app.color.chat_accent') : $r('app.color.chat_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (item.isDraft) {
          Text('草稿')
            .fontSize(11)
            .fontColor($r('app.color.chat_text_tertiary'))
        }
        if (item.isDraft && !this.selecting && item.id === this.selectedId) {
          this.moreIcon()
        }
      }
      .width('100%')
      .padding({ left: 11, right: 11 })
    }
    .layoutWeight(1)
    .height(44)
    .padding(0)
    .borderRadius(15)
    .backgroundColor(Color.Transparent)
    .accessibilityText(item.isDraft ? `${item.title}，草稿` : item.title)
    .onClick((): void => this.selecting ? this.toggleSelected(item.id) : this.onSelect(item.id))
  }

  @Builder
  private conversationRow(item: ConversationItem) {
    if (item.isDraft) {
      Row() {
        this.conversationButton(item)
      }
      .width('100%')
      .height(44)
      .borderRadius(15)
      .backgroundColor(!this.selecting && item.id === this.selectedId ? $r('app.color.chat_accent_surface') : Color.Transparent)
      .bindContextMenu(this.conversationMenu(item.id), ResponseType.LongPress)
    } else {
      Row() {
        this.conversationButton(item)
        if (!this.selecting && item.id === this.selectedId) {
          this.moreButton(item)
        }
      }
      .width('100%')
      .height(44)
      .borderRadius(15)
      .backgroundColor(!this.selecting && item.id === this.selectedId ? $r('app.color.chat_accent_surface') : Color.Transparent)
    }
  }

  @Builder
  private loadingState() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(28)
        .height(28)
        .color($r('app.color.chat_accent'))
      Text('正在加载对话…')
        .fontSize(15)
          .fontColor($r('app.color.chat_text_secondary'))
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .accessibilityText('正在加载对话')
  }

  @Builder
  private emptyState() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.message_badge_plus'))
        .fontSize(32)
        .fontColor([$r('app.color.chat_text_tertiary')])
      if (this.query.trim().length > 0) {
        Text(this.hasMore ? '已加载的对话中没有找到结果' : '没有找到相关对话')
          .fontSize(16)
          .fontColor($r('app.color.chat_text_secondary'))
          .textAlign(TextAlign.Center)
        if (this.hasMore) {
          this.loadMoreButton()
        }
      } else if (!this.loggedIn) {
        Text('公开版仅保留本地草稿')
          .fontSize(16)
          .fontColor($r('app.color.chat_text_secondary'))
        Button('开启新草稿', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontColor($r('app.color.chat_accent_text'))
          .backgroundColor($r('app.color.chat_accent_surface'))
          .height(40)
          .onClick((): void => this.onOpenAccount())
      } else if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(15)
          .fontColor($r('app.color.chat_text_secondary'))
          .textAlign(TextAlign.Center)
        Button('重试', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontColor($r('app.color.chat_accent_text'))
          .backgroundColor($r('app.color.chat_accent_surface'))
          .height(40)
          .onClick((): void => this.refresh())
      } else {
        Text('还没有对话')
          .fontSize(16)
          .fontColor($r('app.color.chat_text_secondary'))
        Button('开启新对话', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontColor($r('app.color.chat_accent_text'))
          .backgroundColor($r('app.color.chat_accent_surface'))
          .height(40)
          .margin({ top: 4 })
          .onClick((): void => this.onNewConversation())
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 20, right: 20, bottom: 44 })
  }

  @Builder
  private statusBanner() {
    if (this.loading) {
      Row({ space: 8 }) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color($r('app.color.chat_accent'))
        Text('正在更新…')
          .fontSize(13)
          .fontColor($r('app.color.chat_text_tertiary'))
      }
      .width('100%')
      .padding({ left: 22, right: 16, bottom: 8 })
    } else if (this.errorText.length > 0) {
      Row({ space: 8 }) {
        Text(this.errorText)
          .fontSize(13)
          .fontColor($r('app.color.chat_text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Button('重试', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .fontSize(13)
          .fontColor($r('app.color.chat_accent_text'))
          .height(44)
          .padding({ left: 6, right: 6 })
          .onClick((): void => this.refresh())
      }
      .width('100%')
      .padding({ left: 22, right: 16, bottom: 4 })
    }
  }

  @Builder
  private loadMoreButton() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 8 }) {
        if (this.loadingMore) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color($r('app.color.chat_accent'))
        }
        Text(this.loadingMore ? '正在加载…' : '加载更多')
          .fontSize(14)
          .fontColor($r('app.color.chat_accent'))
      }
      .justifyContent(FlexAlign.Center)
    }
    .height(44)
    .width('100%')
    .backgroundColor(Color.Transparent)
    .enabled(!this.loadingMore && !this.loading)
    .onClick((): void => this.onLoadMore())
    .accessibilityText(this.loadingMore ? '正在加载更多对话' : '加载更多对话')
  }

  @Builder
  private conversationList() {
    Column() {
      this.statusBanner()
      List({ space: 0 }) {
        ForEach(this.conversationGroups(), (group: ConversationGroup, index: number) => {
          ListItemGroup({ header: () => this.groupHeader(group.label, index === 0), space: 1 }) {
            ForEach(group.items, (item: ConversationItem) => {
              ListItem() {
                this.conversationRow(item)
              }
            }, (item: ConversationItem): string => item.id)
          }
        }, (group: ConversationGroup): string => this.groupKey(group))
        if (this.hasMore) {
          ListItem() {
            this.loadMoreButton()
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .padding({ left: 9.5, right: 9.5 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private avatar() {
    Stack() {
      SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
        .fontSize(28)
        .fontColor([$r('app.color.chat_accent')])
      if (this.loggedIn && this.avatarUrl.length > 0) {
        Image(this.avatarUrl)
          .id('SidebarAccountAvatar')
          .width(30)
          .height(30)
          .objectFit(ImageFit.Cover)
          .borderRadius(15)
          .onComplete(() => {
            hilog.info(0x0000, 'DeepSeekNext', 'avatar rendered');
          })
          .onError((event) => {
            hilog.warn(0x0000, 'DeepSeekNext', 'avatar load failed code=%{public}d', event?.error?.code ?? -1);
          })
      }
    }
    .width(30)
    .height(30)
    .borderRadius(15)
    .backgroundColor($r('app.color.chat_accent_surface'))
    .clip(true)
    .accessibilityLevel('no')
  }

  @Builder
  private moreIcon() {
    Row({ space: 3.5 }) {
      Circle().width(3).height(3).fill($r('app.color.chat_text_tertiary'))
      Circle().width(3).height(3).fill($r('app.color.chat_text_tertiary'))
      Circle().width(3).height(3).fill($r('app.color.chat_text_tertiary'))
    }
    .width(18)
    .height(18)
    .justifyContent(FlexAlign.Center)
    .accessibilityLevel('no')
  }

  @Builder
  private accountRow() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        this.avatar()
        Text(this.loggedIn ? this.accountLabel : '公开版')
          .fontSize(15)
          .fontWeight(FontWeight.Normal)
          .fontColor($r('app.color.chat_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        this.moreIcon()
      }
      .width('100%')
    }
    .id('SidebarAccountButton')
    .width('calc(100% - 19vp)')
    .height(44)
    .padding({ left: 5.5, right: 8, top: 8, bottom: 0 })
    .borderRadius(12)
    .backgroundColor(Color.Transparent)
    .margin({ left: 9.5, right: 9.5, top: 8 })
    .accessibilityText(this.loggedIn ? `${this.accountLabel}，设置` : '公开版设置')
    .onClick((): void => this.onOpenAccount())
  }

  @Builder
  private selectionHeader() {
    Row() {
      Text(this.selectedIds.length > 0 ? `已选择 ${this.selectedIds.length} 个对话` : '选择对话')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.chat_text_primary'))
      Blank()
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(18)
          .fontColor([$r('app.color.chat_text_primary')])
      }
      .id('SidebarSelectionCloseButton')
      .width(34)
      .height(34)
      .padding(0)
      .backgroundColor($r('app.color.chat_surface_raised'))
      .onClick(() => this.leaveSelection())
      .accessibilityText('关闭选择模式')
    }
    .width('100%')
    .height(44)
    .padding({ left: 20.5, right: 13 })
    .margin({ top: 12, bottom: 12 })
  }

  @Builder
  private selectionToolbar() {
    Row() {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.pin'))
            .fontSize(20)
            .fontColor([$r('app.color.chat_text_secondary')])
          Text('置顶').fontSize(15).fontColor($r('app.color.chat_text_secondary'))
        }
      }
      .layoutWeight(1)
      .height(32)
      .padding(0)
      .responseRegion({ x: 0, y: -6, width: '100%', height: 44 })
      .backgroundColor(Color.Transparent)
      .enabled(this.selectedIds.length > 0)
      .onClick(() => this.pinSelected())
      Divider().vertical(true).height(28).color($r('app.color.chat_border_strong'))
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(20)
            .fontColor([$r('app.color.chat_text_secondary')])
          Text('删除').fontSize(15).fontColor($r('app.color.chat_text_secondary'))
        }
      }
      .layoutWeight(1)
      .height(32)
      .padding(0)
      .responseRegion({ x: 0, y: -6, width: '100%', height: 44 })
      .backgroundColor(Color.Transparent)
      .enabled(this.selectedIds.length > 0)
      .onClick(() => this.deleteSelected())
    }
    .width('100%')
    .height(44)
    .border({ width: { top: 1 }, color: $r('app.color.chat_border_strong') })
    .padding({ left: 12, right: 12, top: 12 })
  }

  build() {
    Column() {
      if (this.selecting) {
        this.selectionHeader()
      } else {
        ConversationSearchField({
          value: this.query,
          inputId: 'SidebarSearch',
          enableKeyboard: false,
          onFieldTouch: (event: TouchEvent): void => {
            if (event.type === TouchType.Down) {
              this.onOpenSearch();
            }
          },
          onQueryChange: (value: string): void => {
            this.query = value;
          }
        })
          .margin({ left: 15, right: 15, top: 12, bottom: 12 })
      }

      if (this.loading && this.conversations.length === 0) {
        this.loadingState()
      } else if (this.conversationGroups().length === 0) {
        this.emptyState()
      } else {
        Refresh({ refreshing: $$this.refreshing }) {
          this.conversationList()
        }
        .width('100%')
        .layoutWeight(1)
        .onRefreshing(() => this.refresh())
      }
      if (this.selecting) {
        this.selectionToolbar()
      } else {
        this.accountRow()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.safeTop, bottom: this.safeBottom })
    .backgroundColor($r('app.color.chat_sidebar_background'))
  }
}
