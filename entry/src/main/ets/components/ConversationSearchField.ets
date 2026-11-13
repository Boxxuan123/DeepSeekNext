import {
  CONVERSATION_SEARCH_SHARED_ID,
  CONVERSATION_SEARCH_TRANSITION_DURATION
} from '../models/ConversationSearchTransition';
import { uiMaterial } from '@kit.ArkUI';

/** The shared search control used by the sidebar and the full search page. */
@Component
export struct ConversationSearchField {
  @Prop value: string = '';
  @Prop placeholder: string = '搜索对话内容...';
  @Prop inputId: string = 'ConversationSearchInput';
  @Prop enableKeyboard: boolean = false;
  controller: SearchController = new SearchController();

  onQueryChange: (value: string) => void = (_value: string): void => {};
  onFieldTouch: (event: TouchEvent) => void = (_event: TouchEvent): void => {};
  onFieldAppear: () => void = (): void => {};

  build() {
    Search({ value: this.value, placeholder: this.placeholder, controller: this.controller })
      .id(this.inputId)
      .width('100%')
      .height(44)
      .fontColor($r('app.color.chat_text_primary'))
      .textFont({ size: 15 })
      .placeholderFont({ size: 15 })
      .placeholderColor($r('app.color.chat_text_tertiary'))
      .searchIcon({ size: 19, color: $r('app.color.chat_text_tertiary') })
      .cancelButton({ style: CancelButtonStyle.INPUT })
      .systemMaterial(new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        interactive: true,
        lightEffect: { color: Color.White }
      }))
      .borderRadius(24)
      // Focus is requested by the destination page after the shared morph;
      // defaultFocus would open the IME before the 320 ms transition finishes.
      .defaultFocus(false)
      // The sidebar endpoint is a route trigger, not an editable field. Keep
      // it out of the focus chain so a click cannot start an IME/focus pass
      // immediately before the shared transition.
      .focusable(this.enableKeyboard)
      .enableKeyboardOnFocus(this.enableKeyboard)
      .sharedTransition(CONVERSATION_SEARCH_SHARED_ID, {
        duration: CONVERSATION_SEARCH_TRANSITION_DURATION,
        curve: Curve.EaseInOut
      })
      // Start the sidebar route on touch-down before Search runs its focus
      // transition, avoiding a click-time pause before the shared morph.
      .onTouch((event: TouchEvent): void => this.onFieldTouch(event))
      .onAppear(() => this.onFieldAppear())
      .onChange((value: string): void => this.onQueryChange(value));
  }
}
