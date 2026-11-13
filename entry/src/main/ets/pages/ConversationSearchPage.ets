import { KeyboardAvoidMode } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  ScrollEffectType as HdsScrollEffectType,
  hdsMaterial
} from '@kit.UIDesignKit';
import { ConversationSearchField } from '../components/ConversationSearchField';
import { ConversationSearchItem, ConversationSearchParams, ConversationSearchSelection } from '../models/ConversationSearch';
import { WindowInsets } from '../services/WindowSafeArea';

interface SearchTextPart {
  text: string;
  matched: boolean;
}

@Entry
@Component
struct ConversationSearchPage {
  @StorageLink('windowSafeInsetsPx') private safeInsetsPx: WindowInsets = {
    top: 0, bottom: 0, left: 0, right: 0
  };
  @State private query: string = '';
  @State private items: ConversationSearchItem[] = [];
  private searchController: SearchController = new SearchController();
  private listScroller: Scroller = new Scroller();
  private focusTimer: number | undefined = undefined;

  aboutToAppear(): void {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    const params = this.getUIContext().getRouter().getParams() as ConversationSearchParams;
    if (!params || !Array.isArray(params.items)) {
      return;
    }
    this.items = params.items.filter((item: ConversationSearchItem): boolean => {
      return !!item && item.id.length > 0 && Number.isFinite(item.updatedAt);
    }).map((item: ConversationSearchItem): ConversationSearchItem => ({
      id: item.id,
      title: item.title.trim() || '新对话',
      preview: item.preview.replace(/\s+/g, ' ').trim(),
      updatedAt: item.updatedAt,
      isDraft: item.isDraft === true
    })).sort((left: ConversationSearchItem, right: ConversationSearchItem): number => {
      return right.updatedAt - left.updatedAt;
    });
  }

  aboutToDisappear(): void {
    this.stopEditing();
  }

  pageTransition(): void {
    // The shared search field supplies the visual motion; disable the default
    // full-page slide so the native navigation shell does not compete with it.
    PageTransitionEnter({ type: RouteType.None, duration: 0 });
    PageTransitionExit({ type: RouteType.None, duration: 0 });
  }

  private focusSearch(): void {
    this.focusTimer = setTimeout(() => {
      this.focusTimer = undefined;
      try {
        this.getUIContext().getFocusController().requestFocus('ConversationSearchInput');
      } catch (_) {
        // The page may have left before the component was attached.
      }
    // Wait for the shared field to finish its 320 ms route transition before
    // opening the IME, otherwise the title bar changes geometry mid-morph.
    }, 380);
  }

  private stopEditing(): void {
    if (this.focusTimer !== undefined) {
      clearTimeout(this.focusTimer);
      this.focusTimer = undefined;
    }
    this.searchController.stopEditing();
    this.getUIContext().getFocusController().clearFocus();
  }

  private back(): void {
    this.stopEditing();
    this.getUIContext().getRouter().back();
  }

  private select(item: ConversationSearchItem): void {
    this.stopEditing();
    const selection: ConversationSearchSelection = {
      selectedConversationId: item.id,
      selectionNonce: Date.now().toString()
    };
    this.getUIContext().getRouter().back({ url: 'pages/Index', params: selection });
  }

  private results(): ConversationSearchItem[] {
    const keyword: string = this.query.trim().toLowerCase();
    return keyword.length === 0 ? this.items : this.items.filter((item: ConversationSearchItem): boolean => {
      return item.title.toLowerCase().includes(keyword) || item.preview.toLowerCase().includes(keyword);
    });
  }

  private timeLabel(updatedAt: number): string {
    const date: Date = new Date(updatedAt);
    const today: Date = new Date();
    if (date.getFullYear() === today.getFullYear() && date.getMonth() === today.getMonth() &&
      date.getDate() === today.getDate()) {
      return `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`;
    }
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`;
  }

  private previewText(preview: string): string {
    const keyword: string = this.query.trim().toLowerCase();
    const match: number = keyword.length > 0 ? preview.toLowerCase().indexOf(keyword) : -1;
    const start: number = Math.max(0, match - 12);
    return start > 0 ? `…${preview.slice(start)}` : preview;
  }

  private highlightParts(text: string): SearchTextPart[] {
    const keyword: string = this.query.trim().toLowerCase();
    if (keyword.length === 0) {
      return [{ text, matched: false }];
    }
    const parts: SearchTextPart[] = [];
    const normalized: string = text.toLowerCase();
    let cursor: number = 0;
    let match: number = normalized.indexOf(keyword);
    while (match >= 0) {
      if (match > cursor) {
        parts.push({ text: text.slice(cursor, match), matched: false });
      }
      const end: number = match + keyword.length;
      parts.push({ text: text.slice(match, end), matched: true });
      cursor = end;
      match = normalized.indexOf(keyword, cursor);
    }
    if (cursor < text.length) {
      parts.push({ text: text.slice(cursor), matched: false });
    }
    return parts;
  }

  @Builder
  private titleBarSearch() {
    // HdsNavigation owns the back affordance. Leave its native hit target
    // clear while the shared field occupies the rest of the title bar.
    Row() {
      // HdsNavigation reserves the native back button area before the stack
      // builder. Add a small gap so the search surface does not touch it.
      Blank().width(70)
      ConversationSearchField({
        value: this.query,
        inputId: 'ConversationSearchInput',
        enableKeyboard: true,
        controller: this.searchController,
        onFieldAppear: (): void => this.focusSearch(),
        onQueryChange: (value: string): void => {
          this.query = value;
        }
      })
        .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ right: 14 })
    .hitTestBehavior(HitTestMode.Transparent)
  }

  private titleOptions(): HdsNavigationTitleBarOptions {
    return {
      content: {
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          componentId: 'ConversationSearchBackButton',
          action: (): void => this.back()
        },
        stackBuilder: (): void => {
          this.titleBarSearch();
        }
      },
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: HdsScrollEffectType.IMMERSIVE_GRADIENT_BLUR
        },
        originalStyle: {
          contentStyle: {
            backIconStyle: { iconColor: $r('sys.color.icon_primary') }
          }
        },
        scrollEffectStyle: {
          contentStyle: {
            backIconStyle: { iconColor: $r('sys.color.icon_primary') }
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    };
  }

  @Builder
  private resultRow(item: ConversationSearchItem) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 11.4 }) {
        Stack() {
          SymbolGlyph($r('sys.symbol.message'))
            .fontSize(18)
            .fontColor([$r('app.color.chat_text_secondary')])
        }
        .width(41)
        .height(41)
        .borderRadius(20.5)
        .border({ width: 1, color: $r('app.color.chat_border_strong') })
        Column({ space: 2.5 }) {
          Row({ space: 8 }) {
            Text(item.title)
              .fontSize(16)
              .fontColor($r('app.color.chat_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(this.timeLabel(item.updatedAt))
              .fontSize(11)
              .fontColor($r('app.color.chat_text_tertiary'))
              .maxLines(1)
              .textAlign(TextAlign.End)
          }
          .width('100%')
          if (item.preview.length > 0) {
            Text() {
              ForEach(this.highlightParts(this.previewText(item.preview)), (part: SearchTextPart) => {
                Span(part.text).fontColor(part.matched ? $r('app.color.chat_text_primary') : $r('app.color.chat_text_tertiary'))
              }, (part: SearchTextPart, index: number): string => `${index}-${part.text}`)
            }
            .fontSize(15)
            .fontColor($r('app.color.chat_text_tertiary'))
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
    }
    .id(`ConversationSearchResult-${item.id}`)
    .width('100%')
    .height(68.6)
    .padding({ left: 15, right: 16 })
    .borderRadius(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => this.select(item))
    .accessibilityText(`${item.title}，${item.preview}，${this.timeLabel(item.updatedAt)}`)
  }

  build() {
    HdsNavigation() {
      List({ space: 0, scroller: this.listScroller }) {
        if (this.results().length > 0) {
          ForEach(this.results(), (item: ConversationSearchItem) => {
            ListItem() { this.resultRow(item); }
          }, (item: ConversationSearchItem): string => item.id)
        } else {
          ListItem() {
            Text(this.query.trim().length > 0 ? '未找到相关对话' : '暂无对话')
              .fontSize(15)
              .fontColor($r('app.color.chat_text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 64 })
          }
        }
      }
      .id('ConversationSearchResults')
      .width('100%')
      .height('100%')
      .padding({
        bottom: this.getUIContext().px2vp(this.safeInsetsPx.bottom),
        left: this.getUIContext().px2vp(this.safeInsetsPx.left),
        right: this.getUIContext().px2vp(this.safeInsetsPx.right)
      })
      .contentEndOffset(24)
      .scrollBar(BarState.Off)
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideToolBar(true)
    .titleBar(this.titleOptions())
    .bindToScrollable([this.listScroller])
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
    .backgroundColor($r('app.color.chat_background'))
    .width('100%')
    .height('100%');
  }
}
