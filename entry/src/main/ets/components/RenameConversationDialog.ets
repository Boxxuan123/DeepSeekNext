@CustomDialog
export struct RenameConversationDialog {
  controller?: CustomDialogController;
  @State title: string = '';
  onConfirm: (title: string) => void = (_title: string): void => {};

  build() {
    Column({ space: 20 }) {
      Text('重命名')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .width('100%')
      TextInput({ text: this.title, placeholder: '对话名称' })
        .id('RenameConversationInput')
        .maxLength(100)
        .onChange((value: string) => this.title = value)
        .defaultFocus(true)
      Row({ space: 8 }) {
        Button('取消', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .layoutWeight(1)
          .onClick(() => this.controller?.close())
        Button('保存', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .id('RenameConversationSave')
          .layoutWeight(1)
          .enabled(this.title.trim().length > 0)
          .onClick(() => {
            this.controller?.close();
            this.onConfirm(this.title.trim());
          })
      }
      .width('100%')
    }
    .padding(24)
    .width('100%')
  }
}
