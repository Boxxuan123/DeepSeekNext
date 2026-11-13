import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ChatPageState } from '../models/ChatPageState';
import { ComposerAttachment } from '../models/ComposerAttachment';
import { AttachmentPickerKind, AttachmentPickerService, PickedAttachment } from '../services/AttachmentPickerService';

export interface ChatAttachmentActions {
  notify: (message: string) => void;
  openAttachmentMenu: () => void;
  makeMessageId: (prefix: string) => string;
  clearSentAttachments: () => void;
}

/** Owns local attachment previews. The public build does not upload files. */
export class ChatAttachmentController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private actions: ChatAttachmentActions;
  private attachmentGeneration: number = 0;
  private attachmentUris: Set<string> = new Set();
  private pickedWhileHidden: PickedAttachment[] = [];

  constructor(state: ChatPageState, uiContext: UIContext, actions: ChatAttachmentActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.actions = actions;
  }

  flushPickedWhileHidden(): void {
    if (this.pickedWhileHidden.length > 0) {
      this.acceptPickedAttachments(this.pickedWhileHidden);
      this.pickedWhileHidden = [];
    }
  }

  attachmentsBusy(): boolean {
    return this.state.pickingAttachment;
  }

  showAttachmentMenu(): void {
    if (this.state.chatLoading || this.attachmentsBusy()) {
      return;
    }
    this.uiContext.getFocusController().clearFocus();
    this.actions.openAttachmentMenu();
  }

  async pickAttachments(kind: AttachmentPickerKind): Promise<void> {
    const remaining: number = 9 - this.state.pendingAttachments.length;
    if (remaining <= 0) {
      this.actions.notify('最多添加 9 个附件');
      return;
    }
    if (this.state.pickingAttachment) {
      return;
    }
    const generation: number = this.attachmentGeneration;
    this.state.pickingAttachment = true;
    try {
      const selected: PickedAttachment[] = await AttachmentPickerService.pick(
        this.uiContext.getHostContext() as common.UIAbilityContext, kind, remaining);
      if (generation !== this.attachmentGeneration) {
        selected.forEach((item: PickedAttachment) => this.releaseAttachmentFile(item.uri));
        return;
      }
      if (!this.state.pageVisible) {
        this.pickedWhileHidden = selected;
        return;
      }
      this.acceptPickedAttachments(selected);
    } catch (error) {
      const code: number = (error as BusinessError).code ?? -1;
      hilog.warn(0x0000, 'DeepSeekAttachment', 'picker failed type=%{public}s code=%{public}d', kind, code);
      const message: string = (error as Error).message ?? '';
      this.actions.notify(kind === '照片' ? '当前设备无法启动相机，可从相册选择图片' :
        message.includes('too-large') ? '文件超过 100 MB，请选择较小的文件' : '无法读取所选附件，请重新选择');
    } finally {
      this.state.pickingAttachment = false;
    }
  }

  private acceptPickedAttachments(selected: PickedAttachment[]): void {
    const added: ComposerAttachment[] = selected.map((item: PickedAttachment): ComposerAttachment => {
      this.attachmentUris.add(item.uri);
      return {
        id: this.actions.makeMessageId('attachment'), fileId: '', uri: item.uri, name: item.name,
        mimeType: item.mimeType, size: item.size, phase: 'ready', progress: 1, errorText: ''
      };
    });
    this.state.pendingAttachments = [...this.state.pendingAttachments, ...added];
    if (added.length > 0) {
      this.actions.notify('附件已加入本地预览，公开版未内置在线上传');
    }
  }

  releaseAttachmentFiles(): void {
    this.attachmentUris.forEach((uri: string) => this.releaseAttachmentFile(uri));
    this.pickedWhileHidden.forEach((item: PickedAttachment) => this.releaseAttachmentFile(item.uri));
    this.attachmentUris.clear();
    this.pickedWhileHidden = [];
    this.actions.clearSentAttachments();
  }

  private releaseAttachmentFile(uri: string): void {
    AttachmentPickerService.release(uri).catch(() => {
      // Cache cleanup must not interrupt navigation or attachment selection.
    });
  }

  removeAttachment(id: string): void {
    const item: ComposerAttachment | undefined = this.state.pendingAttachments.find((entry: ComposerAttachment) => entry.id === id);
    if (item) {
      this.attachmentUris.delete(item.uri);
      this.releaseAttachmentFile(item.uri);
    }
    this.state.pendingAttachments = this.state.pendingAttachments.filter((item: ComposerAttachment) => item.id !== id);
  }

  retryAttachment(_id: string): void {
    this.actions.notify('公开版未内置在线附件服务');
  }

  cancelAttachmentUploads(clear: boolean): void {
    this.attachmentGeneration += 1;
    this.state.pendingAttachments = clear ? [] : this.state.pendingAttachments;
  }
}
