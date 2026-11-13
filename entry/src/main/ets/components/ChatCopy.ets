import { pasteboard } from '@kit.BasicServicesKit';
import { UIContext } from '@kit.ArkUI';

function copyNotice(context: UIContext, message: string): void {
  try {
    context.getPromptAction().showToast({ message, duration: 1500 });
  } catch (_) {
    // A disappearing page cannot display a toast; the clipboard result stands.
  }
}

/** Copy is explicit and stays on the device. */
export async function copyChatText(context: UIContext, value: string): Promise<void> {
  if (value.length === 0) {
    return;
  }
  try {
    const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    const property: pasteboard.PasteDataProperty = data.getProperty();
    property.shareOption = pasteboard.ShareOption.LOCALDEVICE;
    data.setProperty(property);
    await pasteboard.getSystemPasteboard().setData(data);
    copyNotice(context, '已复制');
  } catch (_) {
    copyNotice(context, '复制失败，请重试');
  }
}
