import { SymbolGlyphModifier } from '@kit.ArkUI';
import { ChatAttachment, ChatMessage, ChatSource } from '../models/ChatMessage';
import { MarkdownContent } from './MarkdownContent';
import { copyChatText } from './ChatCopy';

@Reusable
@Component
export struct ChatMessageView {
  @Prop @Watch('messageChanged') message: ChatMessage = {
    id: '', role: 'assistant', content: '', reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
  };
  @StorageLink('chatReasoningAutoCollapse') @Watch('reasoningAutoCollapseChanged')
  private reasoningAutoCollapse: boolean = true;
  @Prop showActions: boolean = true;
  @State private reasoningExpanded: boolean = false;
  @State private reasoningHeight: number = 0;
  @State private availableWidth: number = 339;
  private displayedId: string = '';
  onOpenLink: (value: string) => void = (_value: string): void => {};
  onOpenSources: (sources: ChatSource[], selectedId: string) => void =
    (_sources: ChatSource[], _selectedId: string): void => {};
  onSelectText: (text: string) => void = (_text: string): void => {};
  onEdit: (text: string) => void = (_text: string): void => {};
  onShare: (text: string) => void = (_text: string): void => {};
  onAction: (action: string, messageId: string, text: string) => void =
    (_action: string, _messageId: string, _text: string): void => {};

  aboutToAppear(): void {
    this.displayedId = this.message.id;
    this.reasoningExpanded = !this.reasoningAutoCollapse && this.message.reasoning.length > 0;
  }

  aboutToReuse(params: Record<string, Object>): void {
    // Recycled list rows must receive the new message and closures together.
    // Never retain an expanded reasoning panel or callbacks from another row.
    const message: ChatMessage | undefined = params['message'] as ChatMessage | undefined;
    this.message = message ?? {
      id: '', role: 'assistant', content: '', reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
    };
    this.showActions = (params['showActions'] as boolean | undefined) ?? true;
    this.onOpenLink = (params['onOpenLink'] as ((value: string) => void) | undefined) ??
      ((_value: string): void => {});
    this.onOpenSources = (params['onOpenSources'] as ((sources: ChatSource[], selectedId: string) => void) | undefined) ??
      ((_sources: ChatSource[], _selectedId: string): void => {});
    this.onSelectText = (params['onSelectText'] as ((text: string) => void) | undefined) ??
      ((_text: string): void => {});
    this.onEdit = (params['onEdit'] as ((text: string) => void) | undefined) ??
      ((_text: string): void => {});
    this.onShare = (params['onShare'] as ((text: string) => void) | undefined) ??
      ((_text: string): void => {});
    this.onAction = (params['onAction'] as ((action: string, messageId: string, text: string) => void) | undefined) ??
      ((_action: string, _messageId: string, _text: string): void => {});
    this.reasoningExpanded = !this.reasoningAutoCollapse && this.message.reasoning.length > 0;
    this.reasoningHeight = 0;
    this.displayedId = this.message.id;
  }

  private messageChanged(): void {
    if (this.displayedId !== this.message.id) {
      this.displayedId = this.message.id;
      this.reasoningExpanded = !this.reasoningAutoCollapse && this.message.reasoning.length > 0;
      this.reasoningHeight = 0;
    }
  }

  private reasoningAutoCollapseChanged(): void {
    if (this.message.reasoning.length > 0) {
      this.reasoningExpanded = !this.reasoningAutoCollapse;
    }
  }

  private reasoningLabel(): string {
    if (this.message.status === 'streaming' && this.message.content.length === 0) {
      return '正在思考';
    }
    if (this.message.reasoningSeconds !== undefined && this.message.reasoningSeconds > 0) {
      return `已思考（用时 ${Math.round(this.message.reasoningSeconds)} 秒）`;
    }
    return '思考过程';
  }

  private attachmentDetail(attachment: ChatAttachment): string {
    if (attachment.status === 'processing') {
      return '正在处理';
    }
    if (attachment.status === 'error') {
      return '处理失败';
    }
    if (attachment.size <= 0) {
      return '文件';
    }
    if (attachment.size < 1024) {
      return `${attachment.size}B`;
    }
    return attachment.size < 1024 * 1024 ? `${Math.max(1, Math.round(attachment.size / 1024))}KB` :
      `${(attachment.size / (1024 * 1024)).toFixed(1)}MB`;
  }

  private sourceInitial(source: ChatSource): string {
    return (source.siteName?.trim() || source.title.trim() || '网').substring(0, 1).toUpperCase();
  }

  private sourceBadgeColor(index: number): string {
    return ['#3554A5', '#78614E', '#426B63', '#6C5684'][index % 4];
  }

  private userBubbleWidth(): number {
    const context = this.getUIContext();
    const textWidth: number = context.px2vp(context.getMeasureUtils().measureText({
      textContent: this.message.content, fontSize: 16
    }));
    // Keep wrapped bubbles at their maximum width instead of shrinking to the longest wrapped line.
    return Math.min(Math.ceil(textWidth) + 28, this.availableWidth * 0.87);
  }

  private reasoningHasBullet(): boolean {
    return /^\s*[-*+]\s+/.test(this.message.reasoning);
  }

  private reasoningContent(): string {
    // The first list marker shares the timeline column, rather than adding a second indentation.
    return this.message.reasoning.replace(/^\s*[-*+]\s+/, '');
  }

  private updateAvailableWidth(area: Area): void {
    const width: number = Number(area.width);
    if (Number.isFinite(width) && width > 1 && Math.abs(this.availableWidth - width) > 1) {
      this.availableWidth = width;
    }
  }

  @Builder
  private messageMenu() {
    Menu() {
      MenuItem({
        content: '复制',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.doc_text_on_doc_text'))
      })
        .enabled(this.message.content.length > 0)
        .onClick(() => copyChatText(this.getUIContext(), this.message.content))
      MenuItem({
        content: '选择文本',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.character_textbox'))
      })
        .enabled(this.message.content.length > 0)
        .onClick(() => this.onSelectText(this.message.content))
      if (this.message.role === 'user') {
        MenuItem({
          content: '修改',
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.pencil_line'))
        })
          .enabled(this.message.content.length > 0)
          .onClick(() => this.onEdit(this.message.content))
      } else {
        MenuItem({
          content: '重新生成',
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise'))
        })
          .onClick(() => this.onAction('regenerate', this.message.id, this.message.content))
        MenuItem({
          content: '喜欢',
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.hand_thumbsup'))
        })
          .onClick(() => this.onAction('like', this.message.id, this.message.content))
        MenuItem({
          content: '不喜欢',
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.hand_thumbsdown'))
        })
          .onClick(() => this.onAction('dislike', this.message.id, this.message.content))
      }
      MenuItem({
        content: '分享',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrowshape_turn_up_right'))
      })
        .enabled(this.message.content.length > 0)
        .onClick(() => this.onShare(this.message.content))
    }
  }

  @Builder
  private attachments() {
    Column({ space: 8 }) {
      ForEach(this.message.attachments, (attachment: ChatAttachment) => {
        Row({ space: 9 }) {
          if (attachment.previewUri && attachment.mimeType.startsWith('image/')) {
            Image(attachment.previewUri)
              .width(52)
              .height(52)
              .objectFit(ImageFit.Cover)
              .borderRadius(10)
          } else {
            Row() {
              SymbolGlyph($r('sys.symbol.doc_text_fill'))
                .fontSize(27)
                .fontColor([$r('app.color.chat_accent')])
            }
            .width(52)
            .height(52)
            .justifyContent(FlexAlign.Center)
            .backgroundColor($r('app.color.chat_surface'))
            .borderRadius(10)
          }
          Column({ space: 3 }) {
            Text(attachment.name)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.chat_text_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.attachmentDetail(attachment))
              .fontSize(12)
              .fontColor(attachment.status === 'error' ? $r('app.color.chat_danger') : $r('app.color.chat_text_tertiary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width(204)
        .constraintSize({ maxWidth: '100%' })
        .padding(10)
        .borderRadius(17)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: $r('app.color.chat_border') })
      }, (attachment: ChatAttachment): string =>
        `${attachment.id}:${attachment.status}:${attachment.name}:${attachment.size}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  private userMessage() {
    Column({ space: 10 }) {
      if (this.message.attachments.length > 0) {
        this.attachments()
      }
      if (this.message.content.length > 0) {
        Row() {
          Text(this.message.content)
            .fontSize(16)
            .fontColor($r('app.color.chat_text_primary'))
            .lineHeight(24)
            .copyOption(CopyOptions.None)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .width(this.userBubbleWidth())
            .backgroundColor($r('app.color.chat_user_bubble'))
            .borderRadius({ topLeft: 22, topRight: 22, bottomLeft: 22, bottomRight: 4 })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  private reasoningTimeline() {
    Column() {
      Text(this.reasoningHasBullet() ? '•' : '')
        .fontSize(14)
        .fontColor($r('app.color.chat_text_tertiary'))
        .textAlign(TextAlign.Center)
        .width(16)
        .height(22.3)
      Column() {}
        .width(1)
        .layoutWeight(1)
        .backgroundColor($r('app.color.chat_border_strong'))
    }
    .width(16)
    .height(Math.max(22.3, this.reasoningHeight))
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private reasoning() {
    Column({ space: 8 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 12 }) {
          Text(this.reasoningLabel())
            .fontSize(16)
            .fontColor($r('app.color.chat_text_secondary'))
          SymbolGlyph(this.reasoningExpanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([$r('app.color.chat_text_secondary')])
        }
      }
      .height(24)
      .padding({ left: 0, right: 8 })
      .backgroundColor(Color.Transparent)
      .borderRadius(8)
      .onClick(() => this.reasoningExpanded = !this.reasoningExpanded)
      .accessibilityText(`${this.reasoningLabel()}，${this.reasoningExpanded ? '收起' : '展开'}`)
      if (this.reasoningExpanded) {
        Row() {
          // MarkdownContent owns asynchronous formula state and lifecycle.
          // eslint-disable-next-line @performance/hp-arkui-replace-nested-reusable-component-by-builder
          MarkdownContent({
            content: this.reasoningContent(),
            sources: this.message.sources,
            fontSize: 14,
            textColor: $r('app.color.chat_text_secondary'),
            onOpenLink: (value: string) => this.onOpenLink(value),
            onOpenCitation: (id: string) => this.onOpenSources(this.message.sources, id)
          })
            .layoutWeight(1)
            .onAreaChange((_oldArea: Area, newArea: Area) => {
              const height: number = Number(newArea.height);
              if (Number.isFinite(height) && Math.abs(this.reasoningHeight - height) > 0.5) {
                this.reasoningHeight = height;
              }
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 22.6, bottom: 8 })
        .overlay(this.reasoningTimeline, { align: Alignment.TopStart })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ bottom: this.reasoningExpanded ? 12 : 0 })
  }

  @Builder
  private searchSummary() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        Text(this.message.sources.length > 0 ? `搜索到 ${this.message.sources.length} 个网页` :
          this.message.status === 'streaming' ? '正在搜索相关网页' : '未找到可引用的网页')
          .fontSize(16)
          .fontColor($r('app.color.chat_text_secondary'))
        if (this.message.sources.length > 0) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([$r('app.color.chat_text_secondary')])
        }
      }
    }
    .height(24)
    .padding({ left: 0, right: 12 })
    .backgroundColor(Color.Transparent)
    .enabled(this.message.sources.length > 0)
    .onClick(() => this.onOpenSources(this.message.sources, ''))
    .accessibilityText(this.message.sources.length > 0 ? `查看 ${this.message.sources.length} 个搜索来源` : '搜索中')
  }

  @Builder
  private sourcesPill() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          ForEach(this.message.sources.slice(0, 4), (source: ChatSource, index: number) => {
            // Use local site initials because the history payload has no favicon.
            Text(this.sourceInitial(source))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.chat_text_primary'))
              .textAlign(TextAlign.Center)
              .width(17)
              .height(17)
              .backgroundColor(this.sourceBadgeColor(index))
              .borderRadius(9)
              .border({ width: 0.6, color: $r('app.color.chat_background') })
              .position({ x: index * 10, y: 0 })
          }, (source: ChatSource): string => `${source.id}:${source.url}:${source.siteName}:${source.title}`)
        }
        .width(17 + Math.max(0, Math.min(4, this.message.sources.length) - 1) * 10)
        .height(17)
        .accessibilityLevel('no-hide-descendants')
        Text(`${this.message.sources.length} 个网页`)
          .fontSize(14)
          .fontColor($r('app.color.chat_text_secondary'))
      }
    }
    .height(34)
    .padding({ left: 12, right: 12 })
    .backgroundColor(Color.Transparent)
    .border({ width: 0.5, color: $r('app.color.chat_border') })
    .onClick(() => this.onOpenSources(this.message.sources, ''))
    .accessibilityText(`查看 ${this.message.sources.length} 个搜索来源`)
  }

  @Builder
  private assistantActions() {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
          .fontSize(18)
          .fontColor([$r('app.color.chat_text_tertiary')])
      }
      .width(28)
      .height(32)
      .responseRegion({ x: -4, y: -4, width: 36, height: 40 })
      .padding(0)
      .borderRadius(8)
      .backgroundColor(Color.Transparent)
      .enabled(this.message.content.length > 0)
      .onClick(() => copyChatText(this.getUIContext(), this.message.content))
      .accessibilityText('复制回答')
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.hand_thumbsup'))
          .fontSize(18)
          .fontColor([this.message.feedback === 'like' ? $r('app.color.chat_accent') : $r('app.color.chat_text_tertiary')])
      }
      .width(28)
      .height(32)
      .responseRegion({ x: -4, y: -4, width: 36, height: 40 })
      .padding(0)
      .borderRadius(8)
      .backgroundColor(Color.Transparent)
          .onClick(() => this.onAction('like', this.message.id, this.message.content))
      .accessibilityText('赞')
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.hand_thumbsdown'))
          .fontSize(18)
          .fontColor([this.message.feedback === 'dislike' ? $r('app.color.chat_accent') : $r('app.color.chat_text_tertiary')])
      }
      .width(28)
      .height(32)
      .responseRegion({ x: -4, y: -4, width: 36, height: 40 })
      .padding(0)
      .borderRadius(8)
      .backgroundColor(Color.Transparent)
          .onClick(() => this.onAction('dislike', this.message.id, this.message.content))
      .accessibilityText('踩')
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.arrowshape_turn_up_right'))
          .fontSize(18)
          .fontColor([$r('app.color.chat_text_tertiary')])
      }
      .width(28)
      .height(32)
      .responseRegion({ x: -4, y: -4, width: 36, height: 40 })
      .padding(0)
      .borderRadius(8)
      .backgroundColor(Color.Transparent)
      .enabled(this.message.content.length > 0)
      .onClick(() => this.onShare(this.message.content))
      .accessibilityText('分享')
      Blank().layoutWeight(1)
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.arrow_clockwise'))
          .fontSize(18)
          .fontColor([$r('app.color.chat_text_tertiary')])
      }
      .width(28)
      .height(32)
      .responseRegion({ x: -4, y: -4, width: 36, height: 40 })
      .padding(0)
      .borderRadius(8)
      .backgroundColor(Color.Transparent)
          .onClick(() => this.onAction('regenerate', this.message.id, this.message.content))
      .accessibilityText('重新生成')
    }
    .width('100%')
    .height(32)
    .margin({ top: 0 })
  }

  @Builder
  private assistantMessage() {
    Column({ space: 12 }) {
      if (this.message.reasoning.length > 0) {
        this.reasoning()
      }
      if (this.message.sources.length > 0 || this.message.searchQueries.length > 0) {
        this.searchSummary()
      }
      if (this.message.content.length > 0) {
        // MarkdownContent owns asynchronous formula state and lifecycle.
        // eslint-disable-next-line @performance/hp-arkui-replace-nested-reusable-component-by-builder
        MarkdownContent({
          content: this.message.content,
          sources: this.message.sources,
          onOpenLink: (value: string) => this.onOpenLink(value),
          onOpenCitation: (id: string) => this.onOpenSources(this.message.sources, id)
        })
      } else if (this.message.status === 'streaming') {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.chat_accent'))
          Text(this.message.reasoning.length > 0 ? '正在组织回答…' : '正在生成回答…')
            .fontSize(14)
            .fontColor($r('app.color.chat_text_tertiary'))
        }
      }
      if (this.message.status === 'streaming' && this.message.content.length > 0) {
        Row({ space: 6 }) {
          LoadingProgress().width(14).height(14).color($r('app.color.chat_accent'))
          Text('正在生成').fontSize(12).fontColor($r('app.color.chat_text_tertiary'))
        }
      }
      if (this.message.status === 'error' || this.message.status === 'interrupted') {
        Text(this.message.errorText || (this.message.status === 'interrupted' ? '回答已中断，已保留当前内容' : '回答暂时无法加载'))
          .fontSize(13)
          .fontColor($r('app.color.chat_danger'))
          .lineHeight(21)
      }
      if (this.message.sources.length > 0 && this.message.status !== 'streaming') {
        this.sourcesPill()
      }
      if (this.showActions && this.message.status !== 'streaming') {
        this.assistantActions()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private messageContents() {
    if (this.message.role === 'user') {
      this.userMessage()
    } else {
      this.assistantMessage()
    }
  }

  build() {
    if (this.message.status === 'streaming') {
      Column() {
        this.messageContents()
      }
      .width('100%')
      .id(`ChatMessage-${this.message.id}`)
      .onAreaChange((_oldArea: Area, newArea: Area) => this.updateAvailableWidth(newArea))
    } else {
      Column() {
        this.messageContents()
      }
      .width('100%')
      .id(`ChatMessage-${this.message.id}`)
      .onAreaChange((_oldArea: Area, newArea: Area) => this.updateAvailableWidth(newArea))
      .bindContextMenu(this.messageMenu, ResponseType.LongPress, {
        preview: MenuPreviewMode.NONE,
        enableArrow: false
      })
    }
  }
}
