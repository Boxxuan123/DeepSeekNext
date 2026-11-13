import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { url } from '@kit.ArkTS';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { systemShare } from '@kit.ShareKit';
import { ChatMessage, ChatSource } from '../models/ChatMessage';
import { ChatPageState } from '../models/ChatPageState';
import { ChatWorkspaceController } from './ChatWorkspaceController';

export interface ChatMessageActionHandlers {
  regenerate: (messageId: string) => void;
}

/** Native text selection, editing, source links and sharing for a message. */
export class ChatMessageActionsController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private workspace: ChatWorkspaceController;
  private notify: (message: string) => void;
  private handlers: ChatMessageActionHandlers;
  private editFocusTimer: number = -1;

  constructor(state: ChatPageState, uiContext: UIContext, workspace: ChatWorkspaceController,
    notify: (message: string) => void, handlers: ChatMessageActionHandlers) {
    this.state = state;
    this.uiContext = uiContext;
    this.workspace = workspace;
    this.notify = notify;
    this.handlers = handlers;
  }

  invalidate(): void {
    this.state.selectionVisible = false;
    if (this.editFocusTimer !== -1) {
      clearTimeout(this.editFocusTimer);
      this.editFocusTimer = -1;
    }
  }

  handle(action: string, messageId: string, text: string): void {
    if (action === 'regenerate') {
      this.handlers.regenerate(messageId);
      return;
    }
    if (action === 'like' || action === 'dislike') {
      this.setFeedback(messageId, action === 'like' ? 'like' : 'dislike');
      return;
    }
  }

  private setFeedback(messageId: string, feedback: 'like' | 'dislike'): void {
    const index: number = this.state.messages.findIndex((message) => message.id === messageId);
    if (index < 0) {
      return;
    }
    const current: ChatMessage = this.state.messages[index];
    const nextFeedback = current.feedback === feedback ? undefined : feedback;
    const updated: ChatMessage = {
      id: current.id,
      role: current.role,
      content: current.content,
      reasoning: current.reasoning,
      sources: current.sources,
      searchQueries: current.searchQueries,
      attachments: current.attachments,
      status: current.status,
      feedback: nextFeedback,
      reasoningSeconds: current.reasoningSeconds,
      errorText: current.errorText
    };
    const next = [...this.state.messages];
    next[index] = updated;
    this.state.messages = next;
    this.state.messageSource.updateAt(index, updated);
    this.notify(nextFeedback === 'like' ? '已标记为喜欢' : nextFeedback === 'dislike' ? '已标记为不喜欢' : '已取消反馈');
  }

  openSources(sources: ChatSource[], selectedId: string): void {
    this.uiContext.getFocusController().clearFocus();
    this.state.activeSources = sources;
    this.state.selectedSourceId = selectedId;
    this.state.sourcesVisible = true;
  }

  async openSourceLink(value: string): Promise<void> {
    try {
      const parsed = new url.URL(value);
      if ((parsed.protocol !== 'https:' && parsed.protocol !== 'http:') || parsed.username || parsed.password) {
        return;
      }
      const context = this.uiContext.getHostContext() as common.UIAbilityContext;
      await context.startAbility({ action: 'ohos.want.action.viewData', uri: parsed.href });
    } catch (_) {
      this.notify('暂时无法打开这个网页');
    }
  }

  editMessageText(text: string): void {
    if (this.state.chatLoading) {
      this.notify('请先停止当前回答');
      return;
    }
    this.uiContext.getContextMenuController().close();
    this.state.draft = text;
    this.workspace.scheduleSave();
    if (this.editFocusTimer !== -1) {
      clearTimeout(this.editFocusTimer);
    }
    // Wait for the native context menu to close and the populated input to lay out.
    this.editFocusTimer = setTimeout(() => {
      this.editFocusTimer = -1;
      if (!this.state.pageVisible || this.state.draft !== text || this.state.sidebarVisible) {
        return;
      }
      try {
        this.uiContext.getFocusController().requestFocus('ChatDraftInput');
      } catch (_) {
        // The draft remains editable if the input has left the layout.
      }
    }, 300);
  }

  selectMessageText(text: string): void {
    this.uiContext.getContextMenuController().close();
    this.state.selectionText = text;
    this.state.selectionVisible = text.length > 0;
  }

  async shareMessageText(text: string): Promise<void> {
    if (text.trim().length === 0) {
      return;
    }
    this.uiContext.getContextMenuController().close();
    try {
      const context = this.uiContext.getHostContext() as common.UIAbilityContext;
      const data = new systemShare.SharedData({
        utd: uniformTypeDescriptor.UniformDataType.PLAIN_TEXT, content: text, title: 'DeepSeek'
      });
      await new systemShare.ShareController(data).show(context, {
        previewMode: systemShare.SharePreviewMode.DEFAULT, selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (_) {
      this.notify('暂时无法打开分享面板');
    }
  }
}
