import { webview } from '@kit.ArkWeb';
import { MathRenderBridge } from '../services/MathRenderService';

/** The owning page handles lifecycle; this builder adds no component wrapper. */
@Builder
export function MathRenderHost(controller: webview.WebviewController, bridge: MathRenderBridge, onReady: () => void) {
    Web({ src: $rawfile('math/index.html'), controller })
      .javaScriptAccess(true)
      .domStorageAccess(false)
      .onlineImageAccess(false)
      .javaScriptProxy({
        object: bridge, name: 'MathRenderBridge', methodList: ['receive'], controller
      })
      .onPageEnd(() => onReady())
      .width(1)
      .height(1)
      .opacity(0)
      .focusable(false)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no');
}
