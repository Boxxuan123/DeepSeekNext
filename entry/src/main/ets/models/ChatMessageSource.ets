import { ChatMessage } from './ChatMessage';
import { ChatMessageState } from './ChatMessageState';

/** LazyForEach keeps long histories from constructing every message at once. */
export class ChatMessageSource implements IDataSource {
  private items: ChatMessageState[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): ChatMessageState {
    return this.items[index];
  }

  replace(items: ChatMessage[]): void {
    const previous: Map<string, ChatMessageState> = new Map();
    this.items.forEach((item: ChatMessageState) => previous.set(item.message.id, item));
    const last: ChatMessage | undefined = items[items.length - 1];
    this.items = items.map((message: ChatMessage): ChatMessageState => {
      const showActions: boolean = last?.role === 'assistant' && message.id === last.id;
      const row: ChatMessageState | undefined = previous.get(message.id);
      if (row) {
        row.message = message;
        row.showActions = showActions;
        return row;
      }
      return new ChatMessageState(message, showActions);
    });
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }

  updateAt(index: number, item: ChatMessage): void {
    if (index < 0 || index >= this.items.length) {
      return;
    }
    // The list key stays unchanged. Notify @ObjectLink consumers by replacing
    // the observed row's snapshot, rather than replacing the unobserved item.
    this.items[index].message = item;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((item: DataChangeListener) => item !== listener);
  }
}
