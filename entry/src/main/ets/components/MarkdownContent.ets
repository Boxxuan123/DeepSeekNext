import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { ChatSource } from '../models/ChatMessage';
import { ChatMarkdown, MarkdownBlock, MarkdownInline, MarkdownTableCell, MarkdownTableRow } from '../services/ChatMarkdown';
import { ChatMathFormula, ChatMathPreparation } from '../services/ChatMathPreparation';
import { MathRenderResult } from '../services/MathRenderService';
import { copyChatText } from './ChatCopy';

/** Native Markdown layout; only the math typesetter runs in the shared host. */
@Component
export struct MarkdownContent {
  @StorageLink('chatIsDark') private isDark: boolean = true;
  @Prop @Watch('reload') content: string = '';
  @Prop sources: ChatSource[] = [];
  @Prop @Watch('reload') fontSize: number = 16;
  @Prop textColor: ResourceColor = $r('app.color.chat_text_primary');
  @State private blocks: MarkdownBlock[] = [];
  @State private mathAssets: Map<string, MathRenderResult> = new Map();
  @State private failedMathUris: Set<string> = new Set();
  @State private availableWidth: number = 320;
  private generation: number = 0;
  onOpenLink: (value: string) => void = (_value: string): void => {};
  onOpenCitation: (id: string) => void = (_id: string): void => {};

  aboutToAppear(): void {
    this.reload();
  }

  aboutToDisappear(): void {
    this.generation += 1;
  }

  private reload(): void {
    const blocks: MarkdownBlock[] = ChatMarkdown.parse(this.content);
    const work: ChatMathFormula[] = ChatMathPreparation.collect(blocks, this.fontSize);
    // Warm history uses ready SVGs in its first native layout, without a source-text frame.
    this.mathAssets = ChatMathPreparation.cached(work);
    this.blocks = blocks;
    const generation: number = ++this.generation;
    this.prepareMath(work, generation);
  }

  private mathKey(latex: string, display: boolean): string {
    return ChatMathPreparation.key(latex, display, this.fontSize);
  }

  private async prepareMath(work: ChatMathFormula[], generation: number): Promise<void> {
    if (work.every((item: ChatMathFormula) => this.mathAssets.has(item.key))) {
      return;
    }
    const ready: Map<string, MathRenderResult> = await ChatMathPreparation.prepare(work);
    if (this.generation === generation) {
      // One update per content snapshot avoids progressively replacing individual formulas.
      this.mathAssets = ready;
    }
  }

  private asset(latex: string, display: boolean): MathRenderResult | undefined {
    return this.mathAssets.get(this.mathKey(latex, display));
  }

  private hasAsset(latex: string, display: boolean): boolean {
    const asset = this.asset(latex, display);
    return asset !== undefined && !asset.error && asset.uri.length > 0 && !this.failedMathUris.has(asset.uri);
  }

  /** Formula SVGs are generated once and reused; tint them to the active text color. */
  private formulaColorFilter(): ColorFilter {
    let red: number = this.isDark ? 240 : 27;
    let green: number = this.isDark ? 240 : 29;
    let blue: number = this.isDark ? 240 : 33;
    try {
      const metrics: ColorMetrics = ColorMetrics.resourceColor($r('app.color.chat_text_primary'));
      red = metrics.red;
      green = metrics.green;
      blue = metrics.blue;
    } catch (_) {
      // The theme palette remains available through the built-in fallback values.
    }
    return new ColorFilter([
      0, 0, 0, 0, red / 255,
      0, 0, 0, 0, green / 255,
      0, 0, 0, 0, blue / 255,
      0, 0, 0, 1, 0
    ]);
  }

  private markMathFailed(latex: string, display: boolean): void {
    const uri: string = this.asset(latex, display)?.uri ?? '';
    if (uri.length > 0) {
      const failed: Set<string> = new Set(this.failedMathUris);
      failed.add(uri);
      this.failedMathUris = failed;
    }
  }

  private sourceId(inline: MarkdownInline): string {
    const prefix: string = inline.citationKind === 'reference' ? 'reference:' : 'citation:';
    const id: string = prefix + inline.citationId;
    return this.sources.some((source: ChatSource) => source.id === id) ? id : '';
  }

  private isCitation(inline: MarkdownInline): boolean {
    return inline.kind === 'citation' && this.sourceId(inline).length > 0;
  }

  private citationSpace(inline: MarkdownInline): boolean {
    return inline.kind === 'text' && /^[ \t]+$/.test(inline.text);
  }

  private citationIds(inlines: MarkdownInline[], start: number): string[] {
    const ids: string[] = [];
    let index: number = start;
    while (index < inlines.length) {
      if (this.isCitation(inlines[index])) {
        const id: string = this.sourceId(inlines[index]);
        if (!ids.includes(id)) {
          ids.push(id);
        }
        index += 1;
      } else if (this.citationSpace(inlines[index]) && index + 1 < inlines.length &&
        this.isCitation(inlines[index + 1])) {
        index += 1;
      } else {
        break;
      }
    }
    return ids;
  }

  private citationLabel(inlines: MarkdownInline[], start: number): string {
    return this.citationIds(inlines, start).map((id: string) =>
      String(this.sources.findIndex((source: ChatSource) => source.id === id) + 1)).join(' ');
  }

  private citationContinuation(inlines: MarkdownInline[], index: number): boolean {
    if (index === 0 || (!this.isCitation(inlines[index]) && !this.citationSpace(inlines[index]))) {
      return false;
    }
    let previous: number = index - 1;
    while (previous >= 0 && this.citationSpace(inlines[previous])) {
      previous -= 1;
    }
    return previous >= 0 && this.isCitation(inlines[previous]) &&
      (this.isCitation(inlines[index]) || (index + 1 < inlines.length && this.isCitation(inlines[index + 1])));
  }

  private spanKey(inline: MarkdownInline, index: number): string {
    return `${index}:${inline.kind}:${inline.text}:${inline.bold}:${inline.italic}:${inline.strikethrough}`;
  }

  private headingSize(level: number): number {
    return this.fontSize + (level <= 1 ? 10 : level === 2 ? 6 : level === 3 ? 4 : 1);
  }

  private textLineHeight(inlines: MarkdownInline[], size: number): number {
    let height: number = size > this.fontSize ? size * 1.4 : size * (this.fontSize <= 14 ? 1.595 : 1.625);
    inlines.forEach((inline: MarkdownInline) => {
      if (inline.kind === 'math' && this.hasAsset(inline.text, false)) {
        // Fractions and matrices must still enlarge their native text line.
        height = Math.max(height, (this.asset(inline.text, false)?.height ?? 0) * size / this.fontSize + 4);
      }
    });
    return height;
  }

  private blockSpacing(index: number): number {
    if (index === 0) {
      return 0;
    }
    const current: MarkdownBlock = this.blocks[index];
    const previous: MarkdownBlock = this.blocks[index - 1];
    if (current.kind === 'heading') {
      return this.fontSize <= 14 ? 24 : 36;
    }
    if (previous.kind === 'heading' || current.kind === 'table' || current.kind === 'code') {
      return 16;
    }
    if (current.kind === 'math' || previous.kind === 'math') {
      return 8;
    }
    if (current.kind === 'divider' || previous.kind === 'divider') {
      return 12;
    }
    if (current.kind === 'listItem') {
      return previous.kind === 'listItem' ? 14 : 16;
    }
    return 20;
  }

  private hasWideFormula(inlines: MarkdownInline[], size: number): boolean {
    return inlines.some((inline: MarkdownInline) => inline.kind === 'math' &&
      (this.asset(inline.text, false)?.width ?? 0) * size / this.fontSize > this.availableWidth - 12);
  }

  private marker(block: MarkdownBlock): string {
    return block.checked === 'on' ? '☑' : block.checked === 'off' ? '☐' : block.ordered ? `${block.order}.` : '•';
  }

  private cellWidth(block: MarkdownBlock, columnIndex: number): number {
    const columns: number = block.rows[0]?.cells.length ?? 1;
    let width: number = Math.max(150, Math.min(240, this.availableWidth / Math.max(columns, 1)));
    block.rows.forEach((row: MarkdownTableRow) => {
      const cell: MarkdownTableCell | undefined = row.cells[columnIndex];
      cell?.inlines.forEach((inline: MarkdownInline) => {
        if (inline.kind === 'math') {
          width = Math.max(width, (this.asset(inline.text, false)?.width ?? 0) * (this.fontSize - 1) / this.fontSize + 24);
        }
      });
    });
    return width;
  }

  private cellAlign(block: MarkdownBlock, index: number): TextAlign {
    return block.alignments[index] === 'center' ? TextAlign.Center :
      block.alignments[index] === 'right' ? TextAlign.End : TextAlign.Start;
  }

  @Builder
  private spans(inlines: MarkdownInline[], size: number, weight: FontWeight = FontWeight.Normal) {
    ForEach(inlines, (inline: MarkdownInline, index: number) => {
      if (this.citationContinuation(inlines, index)) {
        // One native badge represents a contiguous group of cited sources.
      } else if (inline.kind === 'math' && this.hasAsset(inline.text, false)) {
        ImageSpan(this.asset(inline.text, false)?.uri ?? '')
          .width((this.asset(inline.text, false)?.width ?? this.fontSize) * size / this.fontSize)
          .height((this.asset(inline.text, false)?.height ?? this.fontSize) * size / this.fontSize)
          .verticalAlign(ImageSpanAlignment.CENTER)
          .objectFit(ImageFit.Contain)
          .supportSvg2(true)
          .colorFilter(this.formulaColorFilter())
          .onError(() => this.markMathFailed(inline.text, false))
          .onClick(() => copyChatText(this.getUIContext(), inline.text))
      } else if (inline.kind === 'citation' && this.sourceId(inline).length > 0) {
        Span(` ${this.citationLabel(inlines, index)} `)
          .fontSize(Math.max(10, size * 0.625))
          .fontColor($r('app.color.chat_text_secondary'))
          .fontWeight(FontWeight.Normal)
          .textBackgroundStyle({ color: $r('app.color.chat_inline_code'), radius: 5 })
          .onClick(() => this.onOpenCitation(this.citationIds(inlines, index).join(',')))
      } else if (inline.kind === 'link') {
        Span(inline.text)
          .fontSize(size)
          .fontWeight(inline.bold ? FontWeight.Bold : weight)
          .fontStyle(inline.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontColor($r('app.color.chat_accent'))
          .decoration({ type: TextDecorationType.Underline, color: $r('app.color.chat_accent') })
          .onClick(() => this.onOpenLink(inline.href))
      } else if (inline.kind === 'code' || inline.kind === 'math') {
        Span(inline.text)
          .fontSize(size * 0.92)
          .fontFamily('monospace')
          .fontColor(inline.kind === 'math' ? $r('app.color.chat_text_secondary') : $r('app.color.chat_text_primary'))
          .textBackgroundStyle({ color: $r('app.color.chat_inline_code'), radius: 4 })
      } else {
        Span(inline.text)
          .fontSize(size)
          .fontWeight(inline.bold ? FontWeight.Bold : weight)
          .fontStyle(inline.italic ? FontStyle.Italic : FontStyle.Normal)
          .decoration({ type: inline.strikethrough ? TextDecorationType.LineThrough : TextDecorationType.None })
      }
    }, (inline: MarkdownInline, index: number): string => this.spanKey(inline, index))
  }

  @Builder
  private paragraph(inlines: MarkdownInline[], size: number, weight: FontWeight = FontWeight.Normal) {
    if (this.hasWideFormula(inlines, size)) {
      Column({ space: 4 }) {
        ForEach(inlines, (inline: MarkdownInline, index: number) => {
          if (inline.kind === 'math') {
            this.formula(inline.text, false)
          } else {
            Text() {
              this.spans([inline], size, weight)
            }
            .fontSize(size)
            .fontColor(this.textColor)
            .fontWeight(weight)
            .lineHeight(this.textLineHeight([inline], size))
            .copyOption(CopyOptions.None)
            .width('100%')
          }
        }, (inline: MarkdownInline, index: number): string => this.spanKey(inline, index))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else {
      Text() {
        this.spans(inlines, size, weight)
      }
      .fontSize(size)
      .fontColor(this.textColor)
      .fontWeight(weight)
      .lineHeight(this.textLineHeight(inlines, size))
      .copyOption(CopyOptions.None)
      .width('100%')
    }
  }

  @Builder
  private formula(latex: string, display: boolean = true) {
    Scroll() {
      Row() {
        if (this.hasAsset(latex, display)) {
          Image(this.asset(latex, display)?.uri ?? '')
            .width(this.asset(latex, display)?.width ?? 1)
            .height(this.asset(latex, display)?.height ?? 1)
            .supportSvg2(true)
            .colorFilter(this.formulaColorFilter())
            .syncLoad((this.asset(latex, display)?.byteSize ?? 32769) <= 32768)
            .objectFit(ImageFit.Contain)
            .onError(() => this.markMathFailed(latex, display))
            .onClick(() => copyChatText(this.getUIContext(), latex))
            .accessibilityText(`公式，${latex}，点击复制`)
        } else {
          Text(latex)
            .fontSize(this.fontSize)
            .fontFamily('monospace')
            .fontColor($r('app.color.chat_text_secondary'))
            .copyOption(CopyOptions.None)
            .onClick(() => copyChatText(this.getUIContext(), latex))
        }
      }
      .constraintSize({ minWidth: Math.max(1, this.availableWidth - 8) })
      .justifyContent(display ? FlexAlign.Center : FlexAlign.Start)
      .padding({ left: 4, right: 4, top: 6, bottom: 6 })
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .accessibilityText('公式，可横向滑动查看，点击复制公式')
  }

  @Builder
  private codeBlock(block: MarkdownBlock) {
    Column() {
      Row() {
        Text(block.language || '代码')
          .fontSize(12)
          .fontColor($r('app.color.chat_text_secondary'))
          .maxLines(1)
          .layoutWeight(1)
        Button('复制', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .fontSize(12)
          .fontColor($r('app.color.chat_accent_text'))
          .height(36)
          .padding({ left: 10, right: 10 })
          .onClick(() => copyChatText(this.getUIContext(), block.text))
          .accessibilityText('复制代码')
      }
      .width('100%')
      .padding({ left: 14, right: 4 })
      .backgroundColor($r('app.color.chat_code_header'))
      Scroll() {
        Text(block.text)
          .fontSize(this.fontSize - 2)
          .fontFamily('monospace')
          .fontColor($r('app.color.chat_text_primary'))
          .lineSpacing(LengthMetrics.vp(5))
          .copyOption(CopyOptions.None)
          .padding(14)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Auto)
      .width('100%')
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor($r('app.color.chat_code_background'))
    .clip(true)
    .border({ width: 0.5, color: $r('app.color.chat_border') })
  }

  @Builder
  private table(block: MarkdownBlock) {
    Scroll() {
      Column() {
        ForEach(block.rows, (row: MarkdownTableRow, rowIndex: number) => {
          Row() {
            ForEach(row.cells, (cell: MarkdownTableCell, columnIndex: number) => {
              Text() {
                this.spans(cell.inlines, this.fontSize - 1, row.header ? FontWeight.Bold : FontWeight.Normal)
              }
              .fontSize(this.fontSize - 1)
              .fontColor(this.textColor)
              .fontWeight(row.header ? FontWeight.Bold : FontWeight.Normal)
              .textAlign(this.cellAlign(block, columnIndex))
              .lineSpacing(LengthMetrics.vp(4))
              .copyOption(CopyOptions.None)
              .padding(12)
              .width(this.cellWidth(block, columnIndex))
              .backgroundColor(row.header ? $r('app.color.chat_code_header') : rowIndex % 2 === 0 ? $r('app.color.chat_code_background') : $r('app.color.chat_table_alternate'))
              .border({ width: { right: 0.5, bottom: 0.5 }, color: $r('app.color.chat_border') })
            }, (_cell: MarkdownTableCell, columnIndex: number): string => String(columnIndex))
          }
          .alignItems(VerticalAlign.Top)
        }, (_row: MarkdownTableRow, rowIndex: number): string => String(rowIndex))
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .borderRadius(8)
    .border({ width: 0.5, color: $r('app.color.chat_border') })
    .clip(true)
  }

  @Builder
  private block(block: MarkdownBlock) {
    if (block.kind === 'code') {
      this.codeBlock(block)
    } else if (block.kind === 'math') {
      this.formula(block.text)
    } else if (block.kind === 'divider') {
      Divider().color($r('app.color.chat_border')).margin({ top: 6, bottom: 6 })
    } else if (block.kind === 'table') {
      this.table(block)
    } else if (block.kind === 'heading') {
      this.paragraph(block.inlines, this.headingSize(block.level), FontWeight.Bold)
    } else if (block.kind === 'quote') {
      Row() {
        this.paragraph(block.inlines, this.fontSize - 1)
      }
      .width('100%')
      .padding({ left: 12 + Math.min(block.depth, 5) * 8, right: 8, top: 3, bottom: 3 })
      .border({ width: { left: 2 }, color: $r('app.color.chat_border_strong') })
    } else if (block.kind === 'listItem') {
      Row({ space: 8 }) {
        Text(this.marker(block))
          .fontSize(this.fontSize)
          .fontColor($r('app.color.chat_text_tertiary'))
          .width(block.ordered || block.checked !== 'none' ? undefined : 6)
          .constraintSize({ minWidth: block.ordered || block.checked !== 'none' ? 22 : 6 })
          .textAlign(TextAlign.Center)
          .padding({ top: 1 })
        Column() {
          this.paragraph(block.inlines, this.fontSize)
        }
        .layoutWeight(1)
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')
      .padding({ left: Math.min(block.depth, 6) * 14 })
    } else {
      this.paragraph(block.inlines, this.fontSize)
    }
  }

  build() {
    Column() {
      ForEach(this.blocks, (block: MarkdownBlock, index: number) => {
        Column() {
          this.block(block)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: this.blockSpacing(index) })
      }, (block: MarkdownBlock): string => {
        const tableKey: string = block.kind === 'table' ? JSON.stringify(block.rows) : block.text;
        return `${block.id}:${block.kind}:${block.level}:${block.depth}:${block.checked}:${tableKey}`;
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const width: number = Number(newArea.width);
      if (Number.isFinite(width) && width > 1 && Math.abs(this.availableWidth - width) > 1) {
        this.availableWidth = width;
      }
    })
  }
}
