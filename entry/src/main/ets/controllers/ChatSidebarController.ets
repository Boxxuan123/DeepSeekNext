import { UIContext } from '@kit.ArkUI';
import { ConversationItem } from '../components/ConversationSidebar';
import { ChatPageState } from '../models/ChatPageState';
import { LocalDraft } from '../models/ChatWorkspace';

export interface ChatSidebarActions {
  clearMessages: () => void;
  loadConversation: (id: string) => void;
  saveWorkspace: () => void;
  openRenameDialog: () => void;
  notify: (message: string) => void;
}

/** Owns local drafts in the public build. No account or remote history provider is bundled. */
export class ChatSidebarController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private actions: ChatSidebarActions;

  constructor(state: ChatPageState, uiContext: UIContext, actions: ChatSidebarActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.actions = actions;
    this.state.loggedIn = false;
    this.state.accountLabel = '公开版';
    this.state.accountAvatarUrl = '';
    this.state.remoteConversations = [];
    this.state.remoteSelectedId = '';
    this.state.sidebarHasMore = false;
  }

  invalidate(): void {
    this.state.sidebarLoading = false;
    this.state.sidebarLoadingMore = false;
    this.state.sidebarMutationBusy = false;
  }

  onPageHide(): void {}

  pauseForAttachmentPicker(): void {}

  refreshAccount(): void {
    this.state.loggedIn = false;
    this.state.accountLabel = '公开版';
    this.state.accountAvatarUrl = '';
    this.state.remoteConversations = [];
    this.state.remoteSelectedId = '';
    this.state.sidebarLoading = false;
    this.state.sidebarLoadingMore = false;
    this.state.sidebarHasMore = false;
    this.state.sidebarErrorText = '';
  }

  sidebarConversations(): ConversationItem[] {
    return this.state.drafts.map((item: LocalDraft): ConversationItem => ({
      id: item.id,
      title: item.title,
      updatedAt: item.updatedAt,
      isDraft: true,
      pinned: false
    }));
  }

  loadSidebarData(_force: boolean): void {
    this.refreshAccount();
  }

  deleteConversation(id: string): void {
    if (this.state.currentId === id) {
      this.state.currentId = '';
      this.state.draft = '';
      this.actions.clearMessages();
    }
    this.state.drafts = this.state.drafts.filter((item: LocalDraft) => item.id !== id);
    this.actions.saveWorkspace();
  }

  private canMutateSidebar(): boolean {
    if (this.state.sidebarMutationBusy || this.state.chatLoading) {
      this.actions.notify('请等待当前操作完成');
      return false;
    }
    return true;
  }

  showRenameConversation(id: string): void {
    const item: ConversationItem | undefined = this.sidebarConversations().find((entry: ConversationItem) => entry.id === id);
    if (!item || !this.canMutateSidebar()) {
      return;
    }
    this.uiContext.getContextMenuController().close();
    this.state.renameId = id;
    this.state.renameTitle = item.title;
    this.actions.openRenameDialog();
  }

  renameConversation(id: string, title: string): void {
    if (!this.canMutateSidebar()) {
      return;
    }
    const cleanTitle: string = title.trim();
    if (cleanTitle.length === 0) {
      this.actions.notify('标题不能为空');
      return;
    }
    this.state.drafts = this.state.drafts.map((item: LocalDraft): LocalDraft => item.id === id ? {
      id: item.id, title: cleanTitle.slice(0, 40), updatedAt: Date.now(), isDraft: true,
      text: item.text, deepThinking: item.deepThinking, searchEnabled: item.searchEnabled
    } : item);
    if (this.state.currentId === id) {
      this.state.chatTitle = cleanTitle.slice(0, 40);
    }
    this.actions.saveWorkspace();
  }

  pinConversations(_ids: string[], _pinned: boolean): void {
    this.actions.notify('公开版仅支持本地草稿，暂不支持置顶');
  }

  confirmDeleteConversations(ids: string[]): void {
    const localIds: string[] = ids.filter((id: string) => this.state.drafts.some((item: LocalDraft) => item.id === id));
    if (localIds.length === 0 || !this.canMutateSidebar()) {
      return;
    }
    this.uiContext.getContextMenuController().close();
    this.uiContext.showAlertDialog({
      title: localIds.length === 1 ? '删除草稿' : `删除 ${localIds.length} 个草稿`,
      message: '删除后将无法恢复，确定删除吗？',
      primaryButton: { value: '取消', action: (): void => {} },
      secondaryButton: {
        value: '删除', fontColor: '#FF6868', action: (): void => {
          localIds.forEach((id: string) => this.deleteConversation(id));
        }
      }
    });
  }
}
