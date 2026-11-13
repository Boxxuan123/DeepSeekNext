import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ChatWorkspace, LocalDraft } from '../models/ChatWorkspace';

/** Local UI drafts only. Saving a draft never sends a chat request. */
export class DraftStore {
  private static readonly STORE_NAME: string = 'chat_workspace';
  private static readonly STATE_KEY: string = 'drafts_v1';
  private static writes: Promise<boolean> = Promise.resolve(true);

  static async load(context: common.Context): Promise<ChatWorkspace> {
    const empty: ChatWorkspace = {
      currentId: '', drafts: [], deepThinking: false, searchEnabled: true
    };
    try {
      const store = await preferences.getPreferences(context, { name: DraftStore.STORE_NAME });
      const raw = await store.get(DraftStore.STATE_KEY, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        return empty;
      }
      const saved = JSON.parse(raw) as ChatWorkspace;
      if (!Array.isArray(saved.drafts)) {
        return empty;
      }
      const drafts: LocalDraft[] = saved.drafts.filter((item: LocalDraft) => {
        return item !== null && typeof item.id === 'string' && typeof item.title === 'string' &&
          typeof item.text === 'string' && item.text.trim().length > 0 &&
          typeof item.updatedAt === 'number' && typeof item.deepThinking === 'boolean' &&
          typeof item.searchEnabled === 'boolean';
      }).map((item: LocalDraft): LocalDraft => {
        return {
          id: item.id, title: item.title.slice(0, 40), updatedAt: item.updatedAt,
          isDraft: true, text: item.text.slice(0, 20000),
          deepThinking: item.deepThinking, searchEnabled: item.searchEnabled
        };
      });
      return {
        currentId: typeof saved.currentId === 'string' ? saved.currentId : '',
        drafts: drafts,
        deepThinking: typeof saved.deepThinking === 'boolean' ? saved.deepThinking : false,
        searchEnabled: typeof saved.searchEnabled === 'boolean' ? saved.searchEnabled : true
      };
    } catch (_) {
      return empty;
    }
  }

  static save(context: common.Context, state: ChatWorkspace): Promise<boolean> {
    // Snapshot before awaiting, so a subsequent edit cannot change a queued write.
    const serialized: string = JSON.stringify(state);
    const pending: Promise<boolean> = DraftStore.writes.then(() => DraftStore.write(context, serialized));
    DraftStore.writes = pending;
    return pending;
  }

  static async clear(context: common.Context): Promise<boolean> {
    try {
      const store = await preferences.getPreferences(context, { name: DraftStore.STORE_NAME });
      await store.delete(DraftStore.STATE_KEY);
      await store.flush();
      return true;
    } catch (_) {
      return false;
    }
  }

  private static async write(context: common.Context, serialized: string): Promise<boolean> {
    try {
      const store = await preferences.getPreferences(context, { name: DraftStore.STORE_NAME });
      await store.put(DraftStore.STATE_KEY, serialized);
      await store.flush();
      return true;
    } catch (_) {
      return false;
    }
  }
}
