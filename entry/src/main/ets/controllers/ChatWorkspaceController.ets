import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { ChatPageState } from '../models/ChatPageState';
import { ChatWorkspace, LocalDraft } from '../models/ChatWorkspace';
import { DraftStore } from '../services/DraftStore';

export interface ChatWorkspaceActions {
  notify: (message: string) => void;
}

/** Restores and persists local drafts without owning the page's navigation. */
export class ChatWorkspaceController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private actions: ChatWorkspaceActions;
  private saveTimer: number = -1;
  private workspaceReady: boolean = false;

  constructor(state: ChatPageState, uiContext: UIContext, actions: ChatWorkspaceActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.actions = actions;
  }

  async restoreWorkspace(): Promise<void> {
    const context = this.uiContext.getHostContext() as common.UIAbilityContext;
    const saved: ChatWorkspace = await DraftStore.load(context);
    this.state.drafts = saved.drafts;
    this.state.deepThinking = saved.deepThinking;
    this.state.searchEnabled = saved.searchEnabled;
    const selected = this.state.drafts.find((item: LocalDraft) => item.id === saved.currentId);
    if (selected) {
      this.state.currentId = selected.id;
      this.state.draft = selected.text;
      this.state.deepThinking = selected.deepThinking;
      this.state.searchEnabled = selected.searchEnabled;
    } else {
      this.state.currentId = '';
      this.state.draft = '';
      this.state.deepThinking = saved.deepThinking;
      this.state.searchEnabled = saved.searchEnabled;
    }
    this.workspaceReady = true;
  }

  syncCurrentDraft(): void {
    if (!this.workspaceReady) {
      return;
    }
    if (this.state.draft.trim().length === 0) {
      this.state.drafts = this.state.drafts.filter((item: LocalDraft) => item.id !== this.state.currentId);
      this.state.currentId = '';
      return;
    }
    const timestamp = Date.now();
    if (this.state.currentId.length === 0) {
      this.state.currentId = `draft-${timestamp}`;
    }
    const existing = this.state.drafts.find((item: LocalDraft) => item.id === this.state.currentId);
    if (existing && existing.text === this.state.draft && existing.deepThinking === this.state.deepThinking &&
      existing.searchEnabled === this.state.searchEnabled) {
      return;
    }
    const updated: LocalDraft = {
      id: this.state.currentId,
      title: this.state.draft.trim().split('\n')[0].slice(0, 28),
      updatedAt: timestamp,
      isDraft: true,
      text: this.state.draft,
      deepThinking: this.state.deepThinking,
      searchEnabled: this.state.searchEnabled
    };
    this.state.drafts = [updated, ...this.state.drafts.filter((item: LocalDraft) => item.id !== this.state.currentId)];
  }

  scheduleSave(): void {
    this.syncCurrentDraft();
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.saveWorkspace();
    }, 600);
  }

  async saveWorkspace(): Promise<void> {
    if (!this.workspaceReady) {
      return;
    }
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.syncCurrentDraft();
    const context = this.uiContext.getHostContext() as common.UIAbilityContext;
    try {
      const saved = await DraftStore.save(context, {
        currentId: this.state.currentId,
        drafts: this.state.drafts,
        deepThinking: this.state.deepThinking,
        searchEnabled: this.state.searchEnabled
      });
      if (!saved) {
        this.actions.notify('草稿暂时无法保存到本机');
      }
    } catch (_) {
      this.actions.notify('草稿暂时无法保存到本机');
    }
  }

}
