@Component
export struct ChatWelcome {
  build() {
    Column({ space: 19 }) {
      Image($r('app.media.deepseek_logo'))
        .width(52)
        .height(52)
        .objectFit(ImageFit.Contain)
        .accessibilityText('DeepSeek');
      Text('原生聊天界面预览')
        .fontSize(23)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.chat_text_primary'))
        .textAlign(TextAlign.Center)
        .maxFontScale(1.4);
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 24, right: 24, top: 64 });
  }
}
