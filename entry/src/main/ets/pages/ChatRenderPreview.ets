import { webview } from '@kit.ArkWeb';
import { MathRenderHost } from '../components/MathRenderHost';
import { MathRenderBridge, MathRenderService } from '../services/MathRenderService';
import { ChatMathPreparation } from '../services/ChatMathPreparation';
import { ChatMessage, ChatSource } from '../models/ChatMessage';
import { ChatPageState } from '../models/ChatPageState';
import { ChatRenderSamples } from '../models/ChatRenderSamples';
import { ChatMessageView } from '../components/ChatMessageView';
import { ChatComposer } from '../components/ChatComposer';
import { SearchSourcesSheet } from '../components/SearchSourcesSheet';
import { WindowInsets } from '../services/WindowSafeArea';

@Entry
@Component
@Preview
struct ChatRenderPreview {
  @StorageLink('windowSafeInsetsPx') private safeInsetsPx: WindowInsets = { top: 0, bottom: 0, left: 0, right: 0 };
  @StorageLink('chatRenderScenario') private scenario: string = 'math';
  @State private sourcesVisible: boolean = false;
  @State private sources: ChatSource[] = [];
  @State private selectedSourceId: string = '';
  @State private messages: ChatMessage[] = [];
  @State private composerState: ChatPageState = new ChatPageState();
  private messageScroller: Scroller = new Scroller();
  private mathOwner: number = MathRenderService.createOwner();
  private mathController: webview.WebviewController = new webview.WebviewController();
  private mathBridge: MathRenderBridge = new MathRenderBridge(this.mathOwner);
  private preparationVersion: number = 0;

  aboutToAppear(): void {
    this.prepareScenario(this.scenario);
  }

  aboutToDisappear(): void {
    this.preparationVersion += 1;
    MathRenderService.detach(this.mathOwner);
  }

  private async prepareScenario(scenario: string): Promise<void> {
    const version: number = ++this.preparationVersion;
    const messages: ChatMessage[] = ChatRenderSamples.messages(scenario);
    this.messages = [];
    await ChatMathPreparation.prepareHistory(messages);
    if (version === this.preparationVersion) {
      this.messages = messages;
    }
  }

  private openSources(sources: ChatSource[], selectedId: string): void {
    this.sources = sources;
    this.selectedSourceId = selectedId;
    this.sourcesVisible = true;
  }

  private changeScenario(scenario: string): void {
    this.sourcesVisible = false;
    this.sources = [];
    this.selectedSourceId = '';
    this.scenario = scenario;
    this.prepareScenario(scenario);
    this.messageScroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private latestAssistantId(): string {
    for (let index: number = this.messages.length - 1; index >= 0; index--) {
      if (this.messages[index].role === 'assistant') {
        return this.messages[index].id;
      }
    }
    return '';
  }

  private previewLink(_value: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: '本页为离线排版样例', duration: 1500 });
    } catch (_) {
      // The preview can be closed before the toast is displayed.
    }
  }

  @Builder
  private sourceSheet() {
    SearchSourcesSheet({
      sources: this.sources,
      selectedId: this.selectedSourceId,
      onOpenLink: (value: string) => this.previewLink(value)
    })
  }

  build() {
    Stack() {
      MathRenderHost(this.mathController, this.mathBridge, () => {
        const context = this.getUIContext().getHostContext();
        if (context) {
          MathRenderService.attach(this.mathController, context.cacheDir, this.mathOwner);
        }
      });
      Column() {
        Row() {
          Button('返回', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .fontSize(14)
            .fontColor($r('app.color.chat_accent_text'))
            .height(44)
            .onClick(() => this.getUIContext().getRouter().back())
          Column({ space: 3 }) {
            Text(ChatRenderSamples.title(this.scenario))
              .fontSize(17).fontColor($r('app.color.chat_text_primary')).fontWeight(FontWeight.Medium)
            Text('本地样例 · 不发送请求').fontSize(11).fontColor($r('app.color.chat_text_tertiary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Button('样例', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .fontSize(14)
            .fontColor($r('app.color.chat_accent_text'))
            .height(44)
            .bindMenu([
              { value: '综合数学回归', action: () => this.changeScenario('math') },
              { value: '正态分布公式', action: () => this.changeScenario('normal') },
              { value: '低频、思考与文件', action: () => this.changeScenario('low-frequency') },
              { value: '搜索与引用', action: () => this.changeScenario('search') }
            ])
        }
        .width('100%')
        .height(56)
        List({ space: 24, scroller: this.messageScroller }) {
          ForEach(this.messages, (message: ChatMessage) => {
            ListItem() {
              // Recycled rows replace these event closures in aboutToReuse together with their message.
              // eslint-disable-next-line @performance/hp-arkui-no-func-as-arg-for-reusable-component
              ChatMessageView({
                message,
                showActions: message.id === this.latestAssistantId(),
                onOpenLink: (value: string) => this.previewLink(value),
                onOpenSources: (sources: ChatSource[], selectedId: string) => this.openSources(sources, selectedId),
                onAction: (action: string, _messageId: string, _text: string) => this.previewLink(action)
              })
            }
          }, (message: ChatMessage): string => message.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 22, right: 15, top: 12, bottom: 20 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        ChatComposer({
          state: this.composerState,
          onSend: () => this.previewLink(''),
          onVoice: () => this.previewLink(''),
          onPickAttachment: () => this.previewLink('')
        })
      }
      .height('100%')
      .width('100%')
      .padding({
        top: this.getUIContext().px2vp(this.safeInsetsPx.top),
        bottom: this.getUIContext().px2vp(this.safeInsetsPx.bottom),
        left: this.getUIContext().px2vp(this.safeInsetsPx.left),
        right: this.getUIContext().px2vp(this.safeInsetsPx.right)
      })
      .backgroundColor($r('app.color.chat_background'))
      .bindSheet($$this.sourcesVisible, this.sourceSheet, {
        height: this.selectedSourceId.length > 0 ? '55%' : SheetSize.LARGE,
        dragBar: true,
        showClose: true,
        backgroundColor: $r('app.color.chat_surface'),
        title: { title: '搜索结果' }
      })
    }
    .width('100%')
    .height('100%')
  }
}
