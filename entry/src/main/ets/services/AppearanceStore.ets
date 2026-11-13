import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export type ChatAppearance = 'system' | 'dark' | 'light';

export class AppearanceStore {
  private static readonly STORE_NAME: string = 'chat_appearance';
  private static readonly MODE_KEY: string = 'mode';

  static load(context: common.Context): ChatAppearance {
    try {
      const store = preferences.getPreferencesSync(context, { name: AppearanceStore.STORE_NAME });
      const value: preferences.ValueType = store.getSync(AppearanceStore.MODE_KEY, 'system');
      return value === 'dark' || value === 'light' ? value : 'system';
    } catch (_) {
      return 'system';
    }
  }

  static save(context: common.Context, appearance: ChatAppearance): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: AppearanceStore.STORE_NAME });
      store.putSync(AppearanceStore.MODE_KEY, appearance);
      store.flushSync();
    } catch (_) {
      // A failed preference write should not block the in-memory appearance change.
    }
  }
}
