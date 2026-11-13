import { ChatPageState } from '../models/ChatPageState';

@Component
export struct ChatTextSelection {
  @ObjectLink state: ChatPageState;
  controller: TextController = new TextController();

  build() {
    Scroll() {
      Text(this.state.selectionText, { controller: this.controller })
        .id('MessageSelectionText')
        .fontSize(17)
        .fontColor($r('app.color.chat_text_primary'))
        .width('100%')
        .copyOption(CopyOptions.LocalDevice)
        .padding(20)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
  }
}
