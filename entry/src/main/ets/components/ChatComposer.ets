import { ComposerAttachment } from '../models/ComposerAttachment';
import { ChatPageState } from '../models/ChatPageState';

class ComposerToggleStyle implements AttributeModifier<ToggleAttribute> {
  private selected: boolean;

  constructor(selected: boolean) {
    this.selected = selected;
  }

  applyNormalAttribute(instance: ToggleAttribute): void {
    instance.backgroundColor(
      this.selected ? $r('app.color.chat_accent_surface') : $r('app.color.chat_composer_background'))
      .selectedColor($r('app.color.chat_accent_surface'))
      .border({ width: 1, color: this.selected ? $r('app.color.chat_accent') : $r('app.color.chat_border') });
  }
}

@Component
export struct ChatComposer {
  @ObjectLink state: ChatPageState;
  @Prop safeBottom: number = 0;
  @Prop sending: boolean = false;
  @Prop voiceMode: boolean = false;
  @Prop voiceListening: boolean = false;
  @Prop busy: boolean = false;
  @Prop attachments: ComposerAttachment[] = [];
  @Prop attachmentsBusy: boolean = false;
  @State private editing: boolean = false;
  @State private inputHeight: number = 47;
  private collapseTimer: number = -1;
  onSend: () => void = () => {
  };
  onStop: () => void = () => {
  };
  onVoice: () => void = () => {
  };
  onVoiceTouch: (event: TouchEvent) => void = (_event: TouchEvent) => {
  };
  onDraftTouch: (event: TouchEvent) => void = (_event: TouchEvent) => {
  };
  onPickAttachment: () => void = () => {
  };
  onRemoveAttachment: (id: string) => void = (_id: string) => {
  };
  onRetryAttachment: (id: string) => void = (_id: string) => {
  };
  onDraftChange: (value: string) => void = () => {
  };

  aboutToDisappear(): void {
    this.clearCollapseTimer();
  }

  private expanded(): boolean {
    // Voice mode uses the same compact surface as the empty text composer;
    // only text editing and content that needs extra rows expand the panel.
    return !this.voiceMode && (this.editing || this.state.draft.length > 0 || this.attachments.length > 0);
  }

  private clearCollapseTimer(): void {
    if (this.collapseTimer !== -1) {
      clearTimeout(this.collapseTimer);
      this.collapseTimer = -1;
    }
  }

  private beginEditing(): void {
    this.clearCollapseTimer();
    this.animateEditing(true);
  }

  private endEditing(): void {
    this.clearCollapseTimer();
    // Let a toolbar tap finish before its target moves back into the compact row.
    this.collapseTimer = setTimeout(() => {
      this.collapseTimer = -1;
      this.animateEditing(false);
    }, 180);
  }

  private animateEditing(value: boolean): void {
    if (this.editing === value) {
      return;
    }
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, () => {
      this.editing = value;
    });
  }

  private toggleIconSize(): number {
    return this.expanded() ? 14 : 18;
  }

  private actionIconSize(): number {
    return this.expanded() ? 26 : 29;
  }

  private surfaceHeight(): number {
    return this.expanded() ? this.inputHeight + 38 : (this.voiceMode ? 47 : 44);
  }

  private inputAlignRules(): AlignRuleOption {
    if (this.expanded()) {
      return {
        left: { anchor: '__container__', align: HorizontalAlign.Start },
        right: { anchor: '__container__', align: HorizontalAlign.End },
        top: { anchor: '__container__', align: VerticalAlign.Top }
      };
    }
    return {
      left: { anchor: 'ComposerToggles', align: HorizontalAlign.End },
      right: { anchor: 'ComposerActions', align: HorizontalAlign.Start },
      center: { anchor: '__container__', align: VerticalAlign.Center }
    };
  }

  private actionAlignRules(): AlignRuleOption {
    if (this.expanded()) {
      return {
        right: { anchor: '__container__', align: HorizontalAlign.End },
        bottom: { anchor: '__container__', align: VerticalAlign.Bottom }
      };
    }
    return {
      right: { anchor: '__container__', align: HorizontalAlign.End },
      center: { anchor: '__container__', align: VerticalAlign.Center }
    };
  }

  private togglesAlignRules(): AlignRuleOption {
    if (this.expanded()) {
      return {
        left: { anchor: '__container__', align: HorizontalAlign.Start },
        bottom: { anchor: '__container__', align: VerticalAlign.Bottom }
      };
    }
    return {
      left: { anchor: '__container__', align: HorizontalAlign.Start },
      center: { anchor: '__container__', align: VerticalAlign.Center }
    };
  }

  private controlsLayer(): number {
    return this.expanded() ? 0 : 1;
  }

  private canSend(): boolean {
    return this.state.draft.trim().length > 0 || this.attachments.length > 0;
  }

  private attachmentDetail(item: ComposerAttachment): string {
    if (item.phase === 'error') {
      return item.errorText;
    }
    if (item.phase === 'ready') {
      return '已上传';
    }
    if (item.phase === 'processing') {
      return '正在解析';
    }
    if (item.phase === 'sending') {
      return `正在上传 ${Math.round(item.progress * 100)}%`;
    }
    return item.phase === 'reading' ? '正在读取' : '等待上传';
  }

  @Builder
  private attachmentCards() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.attachments, (item: ComposerAttachment) => {
          Row({ space: 8 }) {
            if (item.mimeType.startsWith('image/')) {
              Image(item.uri)
                .width(42)
                .height(42)
                .objectFit(ImageFit.Cover)
                .borderRadius(7)
            } else {
              SymbolGlyph($r('sys.symbol.doc_text_fill'))
                .fontSize(28)
                .fontColor([$r('app.color.chat_accent')])
                .width(42)
            }
            Column({ space: 3 }) {
              Text(item.name)
                .fontSize(13)
                .fontColor($r('app.color.chat_text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width(120)
              Text(this.attachmentDetail(item))
                .fontSize(11)
                .fontColor(item.phase === 'error' ? $r('app.color.chat_danger') : $r('app.color.chat_text_tertiary'))
                .maxLines(2)
                .width(120)
              if (item.phase === 'error') {
                Button('重试')
                  .fontSize(11)
                  .height(23)
                  .fontColor($r('app.color.chat_accent_text'))
                  .backgroundColor(Color.Transparent)
                  .padding(0)
                  .onClick(() => this.onRetryAttachment(item.id))
              }
            }
            .alignItems(HorizontalAlign.Start)

            Button('×', { type: ButtonType.Circle })
              .id(`RemoveAttachment-${item.id}`)
              .fontSize(20)
              .fontColor($r('app.color.chat_text_secondary'))
              .width(26)
              .height(30)
              .padding(0)
              .backgroundColor(Color.Transparent)
              .onClick(() => this.onRemoveAttachment(item.id))
              .accessibilityText(`移除附件 ${item.name}`)
          }
          .padding(8)
          .borderRadius(12)
          .backgroundColor($r('app.color.chat_surface_raised'))
          .border({
            width: 0.5,
            color: item.phase === 'error' ? $r('app.color.chat_danger') : $r('app.color.chat_border_strong')
          })
        }, (item: ComposerAttachment): string => `${item.id}:${item.phase}:${Math.round(item.progress * 100)}`)
      }
      .padding({ top: 8, bottom: 2 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  private thinkingToggle() {
    Toggle({ type: ToggleType.Button, isOn: this.state.deepThinking }) {
      Row() {
        Image(this.state.deepThinking ? $r('app.media.deep_thinking_selected') : $r('app.media.deep_thinking'))
          .width(this.toggleIconSize())
          .height(this.toggleIconSize())
          .objectFit(ImageFit.Contain)
          .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
        Text('深度思考')
          .fontSize(13)
          .fontColor(this.state.deepThinking ? $r('app.color.chat_accent') : $r('app.color.chat_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width(this.expanded() ? 52 : 0)
          .margin({ left: this.expanded() ? 4 : 0 })
          .opacity(this.expanded() ? 1 : 0)
          .clip(true)
          .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
      }
      .justifyContent(FlexAlign.Center)
    }
    .padding(this.expanded() ? { left: 8, right: 8, top:6,bottom:6 } : 8)
    .borderRadius("50%")
    .attributeModifier(new ComposerToggleStyle(this.state.deepThinking))
    .zIndex(this.controlsLayer())
    .focusOnTouch(false)
    .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
    .onChange((isOn: boolean) => {
      this.state.deepThinking = isOn;
      this.onDraftChange(this.state.draft);
    })
    .accessibilityText(`深度思考，${this.state.deepThinking ? '已开启' : '已关闭'}`)
  }

  @Builder
  private searchToggle() {
    Toggle({ type: ToggleType.Button, isOn: this.state.searchEnabled }) {
      Row() {
        Image(this.state.searchEnabled ? $r('app.media.search_globe_selected') : $r('app.media.search_globe'))
          .width(this.toggleIconSize())
          .height(this.toggleIconSize())
          .objectFit(ImageFit.Contain)
          .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
        Text('智能搜索')
          .fontSize(13)
          .fontColor(this.state.searchEnabled ? $r('app.color.chat_accent') : $r('app.color.chat_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width(this.expanded() ? 52 : 0)
          .margin({ left: this.expanded() ? 4 : 0 })
          .opacity(this.expanded() ? 1 : 0)
          .clip(true)
          .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
      }
      .justifyContent(FlexAlign.Center)
    }
    .padding(this.expanded() ? { left: 8, right: 8, top:6,bottom:6 } : 8)
    .borderRadius("50%")
    .attributeModifier(new ComposerToggleStyle(this.state.searchEnabled))
    .zIndex(this.controlsLayer())
    .focusOnTouch(false)
    .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
    .onChange((isOn: boolean) => {
      this.state.searchEnabled = isOn;
      this.onDraftChange(this.state.draft);
    })
    .accessibilityText(`智能搜索，${this.state.searchEnabled ? '已开启' : '已关闭'}`)
  }

  @Builder
  private voiceHoldInput() {
    Button(this.voiceListening ? '松开完成' : '按住说话')
      .id('VoiceHoldButton')
      .fontSize(16)
      .fontColor($r('app.color.chat_text_tertiary'))
      .width('100%')
      .height(47)
      .padding(0)
      .borderRadius(0)
      .backgroundColor(Color.Transparent)
      .stateEffect(true)
      .enabled(!this.busy && !this.attachmentsBusy &&
        this.attachments.every((item: ComposerAttachment) => item.phase === 'ready'))
      .onTouch((event: TouchEvent) => this.onVoiceTouch(event))
      .accessibilityText(this.voiceListening ? '正在录音，松开完成' : '按住说话');
  }

  @Builder
  private input() {
    Stack() {
      if (this.voiceMode) {
        this.voiceHoldInput()
      } else {
        TextArea({ placeholder: '发消息或按住说话', text: this.state.draft })
          .id('ChatDraftInput')
          .width('100%')
          .fontSize(16)
          .fontColor($r('app.color.chat_text_primary'))
          .placeholderColor($r('app.color.chat_text_tertiary'))
          .placeholderFont({ size: 16 })
          .textAlign(this.expanded() ? TextAlign.Start : TextAlign.Center)
          .caretColor($r('app.color.chat_accent'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .padding({
            left: 4,
            right: 4,
            top: this.expanded() ? 13 : 15,
            bottom: this.expanded() ? 2 : 0
          })
          .constraintSize({ minHeight: this.expanded() ? 47 : 44, maxHeight: this.expanded() ? 120 : 44 })
          .minLines(1)
          .maxLength(20000)
          .enterKeyType(EnterKeyType.NEW_LINE)
          .onTouch((event: TouchEvent) => this.onDraftTouch(event))
          .onFocus(() => this.beginEditing())
          .onBlur(() => this.endEditing())
          .onChange((value: string) => {
            this.state.draft = value;
            this.onDraftChange(value);
          })
          .accessibilityText('消息输入框')
      }
    }
    .width(this.expanded() ? '100%' : 'auto')
    .id('ComposerInput')
    .alignRules(this.inputAlignRules())
    .zIndex(this.expanded() ? 1 : 0)
    .margin(this.expanded() ? { bottom: 38 } : { left: 8, right: 8 })
    .animation({ duration: 180, delay: this.expanded() ? 60 : 0, curve: Curve.EaseInOut })
    .onAreaChange((_oldArea: Area, area: Area) => {
      const height: number = Number(area.height);
      if (Number.isFinite(height) && height >= 47 && Math.abs(height - this.inputHeight) > 0.5) {
        this.inputHeight = height;
      }
    })
  }

  @Builder
  private actionButtons() {
    Row({ space: 11 }) {
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.composer_add'))
          .width(this.actionIconSize())
          .height(this.actionIconSize())
          .objectFit(ImageFit.Contain)
      }
      .id('AttachmentButton')
      .padding(0)
      .backgroundColor(Color.Transparent)
      .stateEffect(true)
      .enabled(!this.busy && !this.attachmentsBusy)
      .responseRegion({
        x: -5,
        y: -5,
        width: this.actionIconSize() + 10,
        height: this.actionIconSize() + 10
      })
      .onClick(() => this.onPickAttachment())
      .accessibilityText('上传文件')

      Button({ type: ButtonType.Circle }) {
        if (this.sending) {
          Stack() {
            Row().width(12).height(12).borderRadius(2).backgroundColor($r('app.color.chat_on_accent'))
          }
          .width(this.actionIconSize())
          .height(this.actionIconSize())
          .borderRadius("50%")
          .backgroundColor($r('app.color.chat_accent'))
        } else if (this.voiceMode) {
          SymbolGlyph($r('sys.symbol.keyboard'))
            .fontSize(this.actionIconSize())
            .fontColor([$r('app.color.chat_text_primary')])
        } else if (this.canSend()) {
          Stack() {
            Image($r('app.media.composer_send'))
              .width(this.expanded() ? 16 : 18)
              .height(this.expanded() ? 16 : 18)
              .objectFit(ImageFit.Contain)
          }
          .width(this.actionIconSize())
          .height(this.actionIconSize())
          .borderRadius("50%")
          .backgroundColor($r('app.color.chat_accent'))
        } else {
          Image($r('app.media.composer_voice'))
            .width(this.actionIconSize())
            .height(this.actionIconSize())
            .objectFit(ImageFit.Contain)
        }
      }
      .id('SendOrVoiceButton')
      .padding(0)
      .backgroundColor(Color.Transparent)
      .stateEffect(true)
      .enabled((!this.busy && !this.attachmentsBusy &&
        this.attachments.every((item: ComposerAttachment) => item.phase === 'ready')) || this.sending)
      .onClick(() => {
        if (this.sending) {
          this.onStop();
        } else if (this.voiceMode) {
          this.onVoice();
        } else if (this.canSend()) {
          this.onSend();
        } else {
          this.onVoice();
        }
      })
      .accessibilityText(this.sending ? '停止生成' :
        (this.voiceMode ? '切换文字输入' : (this.canSend() ? '发送消息' : '切换语音输入')))
    }
    .width(LayoutPolicy.wrapContent)
    .id('ComposerActions')
    .alignRules(this.actionAlignRules())
    .zIndex(this.controlsLayer())
    .animation({ duration: 180, delay: this.expanded() ? 0 : 60, curve: Curve.EaseInOut })
  }

  @Builder
  private composerToggles() {
    Row({ space: 11 }) {
      this.thinkingToggle()
      this.searchToggle()
    }
    .width(LayoutPolicy.wrapContent)
    .id('ComposerToggles')
    .alignRules(this.togglesAlignRules())
    .zIndex(this.controlsLayer())
    .animation({ duration: 180, delay: this.expanded() ? 0 : 60, curve: Curve.EaseInOut })
  }

  @Builder
  private inputSurface() {
    RelativeContainer() {
      this.composerToggles()
      this.input()
      this.actionButtons()
    }
    .width('100%')
    .height(this.surfaceHeight())
    .clip(true)
    .animation({ duration: 240, curve: Curve.EaseInOut })
  }

  build() {
    Column() {
      Column({ space: 8 }) {
        if (this.attachments.length > 0) {
          this.attachmentCards()
        }
        this.inputSurface()
      }
      .width('100%')
      .padding({
        left: 12,
        right: 12,
        top: this.expanded() ? 2 : 5.5,
        bottom: this.expanded() ? 11 : 5.5
      })
      .backgroundColor($r('app.color.chat_composer_background'))
      .borderRadius(28)
      .border({ width: 0.5, color: $r('app.color.chat_border') })
    }
    .width('100%')
    .padding({
      left: 12,
      right: 12,
      top: 4,
      bottom: this.safeBottom
    })
    .backgroundColor($r('app.color.chat_background'))
    // Keep the active touch target mounted while the recording overlay is visible.
    .opacity(this.voiceListening ? 0 : 1)
    .animation({ duration: 160, curve: Curve.EaseOut })
  }
}
