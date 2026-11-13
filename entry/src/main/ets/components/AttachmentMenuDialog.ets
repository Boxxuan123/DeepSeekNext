import { AttachmentPickerKind } from '../services/AttachmentPickerService';

@CustomDialog
export struct AttachmentMenuDialog {
  controller?: CustomDialogController;
  onChoose: (kind: AttachmentPickerKind) => void = (_kind: AttachmentPickerKind) => {};

  @Builder
  private option(kind: AttachmentPickerKind, detail: string) {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(kind).fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.chat_text_primary'))
        Blank()
        Text(detail).fontSize(13).fontColor($r('app.color.chat_text_tertiary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .height(56)
    .width('100%')
    .borderRadius(14)
    .backgroundColor($r('app.color.chat_surface_raised'))
    .onClick(() => {
      this.controller?.close();
      this.onChoose(kind);
    })
    .accessibilityText(kind)
  }

  build() {
    Column({ space: 10 }) {
      Text('添加附件')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.chat_text_primary'))
        .width('100%')
      Text('最多 9 个附件，每个不超过 100 MB')
        .fontSize(12)
        .fontColor($r('app.color.chat_text_tertiary'))
        .width('100%')
        .margin({ bottom: 8 })
      this.option('照片', '使用相机拍摄')
      this.option('图片', '从相册选择')
      this.option('文件', '从设备选择')
    }
    .id('AttachmentMenu')
    .padding(22)
    .width('86%')
    .constraintSize({ maxWidth: 360 })
    .backgroundColor($r('app.color.chat_composer_background'))
    .borderRadius(26)
    .border({ width: 0.5, color: $r('app.color.chat_border_strong') })
  }
}
