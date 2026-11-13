import { uiMaterial } from '@kit.ArkUI';
import { ChatSource } from '../models/ChatMessage';
import { ChatMessageState } from '../models/ChatMessageState';
import { ChatPageState } from '../models/ChatPageState';
import { ChatScrollController } from '../controllers/ChatScrollController';
import { HandPosture, HandPostureService } from '../services/HandPostureService';
import { LiveChatMessageView } from './LiveChatMessageView';

@Component
export struct ChatMessageList {
  @ObjectLink state: ChatPageState;
  @StorageLink('chatHandPosture') private handPosture: string = 'auto';
  @State private detectedHand: HandPosture = 'right';
  @State private buttonRailWidth: number = 0;
  scroll: ChatScrollController | undefined = undefined;
  private readonly handPostureService: HandPostureService = new HandPostureService();

  private scrollController(): ChatScrollController {
    return this.scroll as ChatScrollController;
  }
  onReload: () => void = (): void => {};
  onOpenLink: (value: string) => void = (_value: string): void => {};
  onOpenSources: (sources: ChatSource[], selectedId: string) => void =
    (_sources: ChatSource[], _selectedId: string): void => {};
  onEdit: (text: string) => void = (_text: string): void => {};
  onSelect: (text: string) => void = (_text: string): void => {};
  onShare: (text: string) => void = (_text: string): void => {};
  onAction: (action: string, messageId: string, text: string) => void =
    (_action: string, _messageId: string, _text: string): void => {};

  aboutToAppear(): void {
    this.detectedHand = this.handPostureService.start((hand: HandPosture): void => {
      this.detectedHand = hand;
    });
  }

  aboutToDisappear(): void {
    this.handPostureService.stop();
  }

  private buttonHand(): HandPosture {
    if (this.handPosture === 'left') {
      return 'left';
    }
    if (this.handPosture === 'right') {
      return 'right';
    }
    return this.detectedHand;
  }

  private buttonOffsetX(): number {
    if (this.buttonHand() !== 'left' || this.buttonRailWidth <= 0) {
      return 0;
    }
    return -(this.buttonRailWidth - 70);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      List({ space: 24, scroller: this.scrollController().scroller }) {
        if (this.state.chatPartial) {
          ListItem() {
            Text('部分较早的消息暂时无法显示')
              .fontSize(13)
              .fontColor($r('app.color.chat_text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center);
          }
        }
        LazyForEach(this.state.messageSource, (row: ChatMessageState) => {
          ListItem() {
            // The observer wrapper retains the reusable ChatMessageView child.
            // eslint-disable-next-line @performance/hp-arkui-use-reusable-component
            LiveChatMessageView({
              row: row,
              onOpenLink: (value: string) => this.onOpenLink(value),
              onOpenSources: (sources: ChatSource[], selectedId: string) => this.onOpenSources(sources, selectedId),
              onEdit: (text: string) => this.onEdit(text),
              onSelectText: (text: string) => this.onSelect(text),
              onShare: (text: string) => this.onShare(text),
              onAction: (action: string, messageId: string, text: string) =>
                this.onAction(action, messageId, text)
            });
          }
          .constraintSize({ minHeight: this.scrollController().replyMinimumHeight(row.message.id) })
          .align(Alignment.TopStart)
          .onAreaChange((oldArea: Area, area: Area) => this.scrollController().messageAreaChanged(row.message.id, oldArea, area))
        }, (row: ChatMessageState) => row.message.id);
        if (this.state.chatLoading && this.state.activeCompletionId.length === 0) {
          ListItem() {
            Row({ space: 12 }) {
              LoadingProgress().width(24).height(24).color($r('app.color.chat_accent'));
              Text('正在加载对话…').fontSize(15).fontColor($r('app.color.chat_text_secondary'));
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 36, bottom: 36 });
          }
        } else if (this.state.chatErrorText.length > 0) {
          ListItem() {
            Column({ space: 12 }) {
              Text(this.state.chatErrorText).fontSize(15).fontColor($r('app.color.chat_text_secondary')).textAlign(TextAlign.Center);
              Button('重试', { type: ButtonType.Capsule })
                .height(40)
                .fontSize(14)
                .fontColor($r('app.color.chat_accent_text'))
                .backgroundColor($r('app.color.chat_accent_surface'))
                .onClick(() => this.onReload());
            }
            .width('100%')
            .padding({ top: 36, bottom: 36 });
          }
        } else if (this.state.messages.length === 0) {
          ListItem() {
            Text('这条对话还没有消息')
              .fontSize(15)
              .fontColor($r('app.color.chat_text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 36 });
          }
        }
      }
      .id('ConversationMessageList')
      .height('100%')
      .width('100%')
      .padding({ left: 22, right: 15, top: 12, bottom: 20 })
      // HDS reserves the title-bar safe area; unclipped rows supply its gradient backdrop.
      .clip(false)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .cachedCount(3, true)
      .opacity(this.state.historyPositioning ? 0 : 1)
      .maintainVisibleContentPosition(true)
      .onAreaChange((_oldArea: Area, area: Area) => this.scrollController().chatViewportChanged(area))
      .onWillScroll((offset: number, _state: ScrollState, source: ScrollSource) => {
        this.scrollController().beforeChatScroll(offset, source);
      })
      .onDidScroll(() => this.scrollController().afterChatScroll())
      .onReachEnd(() => this.scrollController().reachedEnd())
      .onScrollStop(() => this.scrollController().scrollStopped())
      if (this.state.historyPositioning) {
        Column() {
          LoadingProgress().width(28).height(28).color($r('app.color.chat_accent'));
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .hitTestBehavior(HitTestMode.Block);
      }
      if (this.state.jumpToBottomVisible && !this.state.historyPositioning) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(18)
            .fontColor([$r('app.color.chat_text_primary')]);
        }
        .id('ScrollToLatestButton')
        .width(40)
        .height(40)
        .padding(0)
        .buttonStyle(ButtonStyleMode.NORMAL)
        .margin({ right: 15, bottom: 8 })
        .offset({ x: this.buttonOffsetX(), y: 0 })
        .animation({ duration: 220, curve: Curve.EaseInOut })
        .accessibilityText('回到最新消息')
        .onClick(() => this.scrollController().jumpToLatest())
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THIN,
          interactive: true,
          lightEffect: { color: Color.White }
        }));
      }
    }
    .layoutWeight(1)
    .width('100%')
    .clip(false)
    .onAreaChange((_oldArea: Area, area: Area) => {
      const width: number = Number(area.width);
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.buttonRailWidth) > 1) {
        this.buttonRailWidth = width;
      }
    })
  }
}
