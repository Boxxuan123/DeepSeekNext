import { UIContext } from '@kit.ArkUI';
import { ChatPageState } from '../models/ChatPageState';
import { LocalDraft } from '../models/ChatWorkspace';
import { ChatAttachmentController } from './ChatAttachmentController';
import { ChatScrollController } from './ChatScrollController';
import { ChatWorkspaceController } from './ChatWorkspaceController';

export interface ChatConversationActions {
  notify: (message: string) => void;
  setSidebarVisible: (visible: boolean) => void;
}

/** Owns local conversation state in the public build. Online providers are intentionally omitted. */
export class ChatConversationController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private scroll: ChatScrollController;
  private attachments: ChatAttachmentController;
  private workspace: ChatWorkspaceController;
  private actions: ChatConversationActions;

  constructor(state: ChatPageState, uiContext: UIContext, scroll: ChatScrollController,
    attachments: ChatAttachmentController, workspace: ChatWorkspaceController, actions: ChatConversationActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.scroll = scroll;
    this.attachments = attachments;
    this.workspace = workspace;
    this.actions = actions;
  }

  clearSentAttachments(): void {}

  regenerateLastResponse(_messageId: string): void {
    this.actions.notify('公开版未内置在线模型服务适配器');
  }

  invalidateRequests(): void {
    this.stopCompletion();
    this.state.chatLoading = false;
    this.state.sourcesVisible = false;
  }

  newConversation(): void {
    this.uiContext.getFocusController().clearFocus();
    this.workspace.syncCurrentDraft();
    this.state.currentId = '';
    this.state.remoteSelectedId = '';
    this.clearMessages();
    this.state.draft = '';
    this.actions.setSidebarVisible(false);
    this.workspace.saveWorkspace();
  }

  selectConversation(id: string): void {
    this.uiContext.getFocusController().clearFocus();
    this.workspace.syncCurrentDraft();
    const selected: LocalDraft | undefined = this.state.drafts.find((item: LocalDraft) => item.id === id);
    if (selected) {
      this.state.remoteSelectedId = '';
      this.clearMessages();
      this.state.currentId = selected.id;
      this.state.draft = selected.text;
      this.state.deepThinking = selected.deepThinking;
      this.state.searchEnabled = selected.searchEnabled;
    } else {
      this.actions.notify('公开版只支持本地草稿');
    }
    this.actions.setSidebarVisible(false);
    this.workspace.saveWorkspace();
  }

  clearMessages(): void {
    this.scroll.reset();
    this.attachments.cancelAttachmentUploads(true);
    this.attachments.releaseAttachmentFiles();
    this.state.messages = [];
    this.state.messageSource.replace([]);
    this.state.chatTitle = '';
    this.state.jumpToBottomVisible = false;
    this.state.chatLoading = false;
    this.state.chatErrorText = '';
    this.state.chatPartial = false;
    this.state.sourcesVisible = false;
    this.state.activeSources = [];
    this.state.selectedSourceId = '';
    this.state.historyPositioning = false;
    this.state.activeCompletionId = '';
  }

  loadConversation(_id: string): void {
    this.state.chatLoading = false;
    this.state.historyPositioning = false;
    this.state.chatErrorText = '公开版未包含在线历史适配器，请使用本地草稿';
  }

  makeMessageId(prefix: string): string {
    return `${prefix}-${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
  }

  sendMessage(_promptOverride?: string): void {
    if (this.state.chatLoading || this.state.sidebarMutationBusy || this.attachments.attachmentsBusy()) {
      return;
    }
    this.actions.notify('公开版未内置在线模型服务适配器；当前仅提供原生界面和离线预览');
  }

  stopCompletion(): void {
    this.state.activeCompletionId = '';
    this.state.chatLoading = false;
  }
}
