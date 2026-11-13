import { UIContext } from '@kit.ArkUI';
import { ConversationItem } from '../components/ConversationSidebar';
import { ChatMessage } from '../models/ChatMessage';
import { ChatPageState } from '../models/ChatPageState';
import { LocalDraft } from '../models/ChatWorkspace';
import { ConversationSearchItem, ConversationSearchParams, ConversationSearchSelection } from '../models/ConversationSearch';
import { ChatAttachmentActions, ChatAttachmentController } from './ChatAttachmentController';
import { ChatConversationActions, ChatConversationController } from './ChatConversationController';
import { ChatMessageActionsController } from './ChatMessageActionsController';
import { ChatScrollController } from './ChatScrollController';
import { ChatSidebarActions, ChatSidebarController } from './ChatSidebarController';
import { ChatVoiceActions, ChatVoiceController } from './ChatVoiceController';
import { ChatWorkspaceActions, ChatWorkspaceController } from './ChatWorkspaceController';

export interface ChatPageDialogs {
  openAttachments: () => void;
  openRename: () => void;
  close: () => void;
}

/** Coordinates page lifecycle and routing; each feature owns its own effects. */
export class ChatPageController {
  readonly attachments: ChatAttachmentController;
  readonly conversation: ChatConversationController;
  readonly messageActions: ChatMessageActionsController;
  readonly scroll: ChatScrollController;
  readonly sidebar: ChatSidebarController;
  readonly voice: ChatVoiceController;
  readonly workspace: ChatWorkspaceController;
  private state: ChatPageState;
  private uiContext: UIContext;
  private dialogs: ChatPageDialogs;
  private searchSelectionNonce: string = '';

  constructor(state: ChatPageState, uiContext: UIContext, dialogs: ChatPageDialogs) {
    this.state = state;
    this.uiContext = uiContext;
    this.dialogs = dialogs;
    const workspaceActions: ChatWorkspaceActions = {
      notify: (message: string) => this.notify(message)
    };
    this.workspace = new ChatWorkspaceController(state, uiContext, workspaceActions);
    this.scroll = new ChatScrollController(state, uiContext);
    const attachmentsActions: ChatAttachmentActions = {
      notify: (message: string) => this.notify(message),
      openAttachmentMenu: () => this.dialogs.openAttachments(),
      makeMessageId: (prefix: string): string => this.conversation.makeMessageId(prefix),
      clearSentAttachments: () => this.conversation.clearSentAttachments()
    };
    this.attachments = new ChatAttachmentController(state, uiContext, attachmentsActions);
    const conversationActions: ChatConversationActions = {
      notify: (message: string) => this.notify(message),
      setSidebarVisible: (visible: boolean) => this.setSidebarVisible(visible)
    };
    this.messageActions = new ChatMessageActionsController(state, uiContext, this.workspace,
      (message: string) => this.notify(message), {
        regenerate: (messageId: string): void => this.conversation.regenerateLastResponse(messageId)
      });
    this.conversation = new ChatConversationController(state, uiContext, this.scroll, this.attachments,
      this.workspace, conversationActions);
    const sidebarActions: ChatSidebarActions = {
      clearMessages: () => this.conversation.clearMessages(),
      loadConversation: (id: string) => this.conversation.loadConversation(id),
      saveWorkspace: () => this.workspace.saveWorkspace(),
      openRenameDialog: () => this.dialogs.openRename(),
      notify: (message: string) => this.notify(message)
    };
    this.sidebar = new ChatSidebarController(state, uiContext, sidebarActions);
    const voiceActions: ChatVoiceActions = {
      notify: (message: string) => this.notify(message),
      sendMessage: (text: string) => this.conversation.sendMessage(text),
      attachmentsBusy: (): boolean => this.attachments.attachmentsBusy()
    };
    this.voice = new ChatVoiceController(state, uiContext, voiceActions);
  }

  onPageShow(): void {
    this.state.pageVisible = true;
    // A route can return while the native drawer is still finishing its
    // dismissal. Keep the home page's overlay state settled on every resume.
    if (this.state.sidebarVisible) {
      this.state.sidebarVisible = false;
    }
    // Reload local drafts after returning from Settings, where the user can
    // clear local data while this page is kept alive by the router.
    this.workspace.restoreWorkspace();
    this.sidebar.refreshAccount();
    this.attachments.flushPickedWhileHidden();
    const selection = this.uiContext.getRouter().getParams() as ConversationSearchSelection | undefined;
    if (selection?.selectionNonce && selection.selectionNonce !== this.searchSelectionNonce) {
      this.searchSelectionNonce = selection.selectionNonce;
      this.conversation.selectConversation(selection.selectedConversationId);
    }
  }

  onPageHide(): void {
    this.voice.stopVoiceInput();
    this.sidebar.onPageHide();
    if (this.state.pickingAttachment) {
      this.state.pageVisible = false;
      this.sidebar.pauseForAttachmentPicker();
      this.workspace.saveWorkspace();
      return;
    }
    this.invalidateRequests();
    this.workspace.saveWorkspace();
  }

  aboutToDisappear(): void {
    this.invalidateRequests();
    this.attachments.releaseAttachmentFiles();
    this.workspace.saveWorkspace();
  }

  private invalidateRequests(): void {
    this.voice.stopVoiceInput();
    this.state.pageVisible = false;
    this.scroll.reset();
    this.dialogs.close();
    this.uiContext.getContextMenuController().close();
    this.messageActions.invalidate();
    this.attachments.cancelAttachmentUploads(false);
    this.conversation.invalidateRequests();
    this.sidebar.invalidate();
  }

  onBackPress(): boolean {
    if (this.state.sidebarVisible) {
      this.setSidebarVisible(false);
      return true;
    }
    return false;
  }

  setSidebarVisible(visible: boolean): void {
    if (this.state.sidebarVisible === visible) {
      return;
    }
    this.uiContext.getFocusController().clearFocus();
    this.uiContext.animateTo({ duration: 280, curve: Curve.EaseInOut }, () => {
      this.state.sidebarVisible = visible;
    });
  }

  openAccount(): void {
    this.notify('公开版未内置在线账号或模型服务');
  }

  openConversationSearch(): void {
    this.uiContext.getFocusController().clearFocus();
    this.workspace.syncCurrentDraft();
    const items: ConversationSearchItem[] = this.sidebar.sidebarConversations().map((item: ConversationItem): ConversationSearchItem => {
      const local: LocalDraft | undefined = this.state.drafts.find((draft: LocalDraft) => draft.id === item.id);
      const preview: string = local?.text ?? (item.id === this.state.remoteSelectedId ?
        this.state.messages.map((message: ChatMessage) => message.content).join('\n') : '');
      return { id: item.id, title: item.title, preview: preview, updatedAt: item.updatedAt, isDraft: item.isDraft };
    });
    const params: ConversationSearchParams = { items: items };
    // Keep the drawer mounted while the route is pushed. It is the source of
    // the shared search field; hiding it first would move/remove the source
    // before the router can start the transition.
    this.state.searchTransitionActive = true;
    try {
      this.uiContext.getRouter().pushUrl({ url: 'pages/ConversationSearchPage', params: params }).catch(() => {
        this.state.searchTransitionActive = false;
        this.notify('暂时无法打开搜索页面');
      });
    } catch (_) {
      this.state.searchTransitionActive = false;
      this.notify('暂时无法打开搜索页面');
    }
  }

  notify(message: string): void {
    try {
      this.uiContext.getPromptAction().showToast({ message: message, duration: 2200 });
    } catch (_) {
      // A toast can be skipped while the window is leaving the foreground.
    }
  }
}
