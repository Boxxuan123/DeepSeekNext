import { url } from '@kit.ArkTS';
import { ChatSource } from '../models/ChatMessage';

function sourceNumber(sources: ChatSource[], source: ChatSource): string {
  return String(sources.findIndex((item: ChatSource) => item.id === source.id) + 1);
}

function hostName(value: string): string {
  try {
    const parsed = new url.URL(value);
    return parsed.hostname.replace(/^www\./, '');
  } catch (_) {
    return '网页';
  }
}

function safeLink(value: string): boolean {
  try {
    const parsed = new url.URL(value);
    return (parsed.protocol === 'https:' || parsed.protocol === 'http:') &&
      parsed.hostname.length > 0 && parsed.username.length === 0 && parsed.password.length === 0;
  } catch (_) {
    return false;
  }
}

function siteName(source: ChatSource): string {
  return source.siteName?.trim() || hostName(source.url);
}

@Component
// Each existing source row must react when the open sheet switches between associated and all sources.
// eslint-disable-next-line @performance/avoid-overusing-custom-component-check
struct SearchSourceCard {
  @Prop source: ChatSource = { id: '', title: '', url: '', snippet: '' };
  @Prop number: string = '';
  @Prop associated: boolean = false;
  onOpenLink: (value: string) => void = (_value: string): void => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      Column() {
        Row({ space: 10 }) {
          Text(siteName(this.source).substring(0, 1).toUpperCase())
            .fontSize(11)
            .fontColor($r('app.color.chat_text_primary'))
            .textAlign(TextAlign.Center)
            .width(18)
            .height(18)
            .backgroundColor($r('app.color.chat_surface_raised'))
            .borderRadius(9)
            .flexShrink(0)
          Text(siteName(this.source))
            .fontSize(14)
            .fontColor($r('app.color.chat_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.source.date !== undefined && this.source.date.length > 0) {
            Text(this.source.date)
              .fontSize(14)
              .fontColor($r('app.color.chat_text_tertiary'))
              .maxLines(1)
              .flexShrink(0)
          }
          Blank().layoutWeight(1)
          Text(this.number)
            .fontSize(12)
            .fontColor($r('app.color.chat_text_secondary'))
            .textAlign(TextAlign.Center)
            .width(18)
            .height(18)
            .backgroundColor($r('app.color.chat_code_background'))
            .borderRadius(9)
            .flexShrink(0)
        }
        .width('100%')
        .height(20)
        Text(this.source.title || hostName(this.source.url))
          .fontSize(16)
          .fontColor($r('app.color.chat_text_primary'))
          .lineHeight(23)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 12 })
        if (this.source.snippet.length > 0) {
          Text(this.source.snippet)
            .fontSize(14)
            .fontColor($r('app.color.chat_text_tertiary'))
            .lineHeight(20.6)
            .maxLines(this.associated ? 4 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 8 })
        }
        if (!safeLink(this.source.url)) {
          Text('原始链接暂不可用')
            .fontSize(12)
            .fontColor($r('app.color.chat_text_tertiary'))
            .margin({ top: 8 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .width('100%')
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .enabled(safeLink(this.source.url))
    .onClick(() => this.onOpenLink(this.source.url))
    .accessibilityText(`${this.number}，${this.source.title}，${hostName(this.source.url)}`)
  }
}

/** Selection and visibility stay in the page; props keep an open sheet up to date. */
@Component
// Own @Prop dependencies keep sheet filtering reactive while its native overlay remains mounted.
// eslint-disable-next-line @performance/avoid-overusing-custom-component-check
export struct SearchSourcesSheet {
  @Prop sources: ChatSource[] = [];
  @Prop selectedId: string = '';
  onOpenLink: (value: string) => void = (_value: string): void => {};

  private selectedIds(): string[] {
    return this.selectedId.split(',').map((id: string) => id.trim()).filter((id: string) => id.length > 0);
  }

  private visibleSources(): ChatSource[] {
    const selected: string[] = this.selectedIds();
    return selected.length > 0 ? this.sources.filter((source: ChatSource) => selected.includes(source.id)) : this.sources;
  }

  build() {
    List({ space: 28 }) {
      ForEach(this.visibleSources(), (source: ChatSource) => {
        ListItem() {
          SearchSourceCard({
            source: source,
            number: sourceNumber(this.sources, source),
            associated: this.selectedIds().length > 0,
            onOpenLink: (value: string) => this.onOpenLink(value)
          })
        }
      }, (source: ChatSource): string => source.id)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 15, right: 15, top: 8, bottom: 24 })
    .backgroundColor($r('app.color.chat_surface'))
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
  }
}
