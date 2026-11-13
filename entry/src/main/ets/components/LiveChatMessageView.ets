import { ChatSource } from '../models/ChatMessage';
import { ChatMessageState } from '../models/ChatMessageState';
import { ChatMessageView } from './ChatMessageView';

/** Observes streaming snapshots while retaining the row and reasoning panel. */
@Component
export struct LiveChatMessageView {
  @ObjectLink row: ChatMessageState;
  onOpenLink: (value: string) => void = (_value: string): void => {};
  onOpenSources: (sources: ChatSource[], selectedId: string) => void =
    (_sources: ChatSource[], _selectedId: string): void => {};
  onSelectText: (text: string) => void = (_text: string): void => {};
  onEdit: (text: string) => void = (_text: string): void => {};
  onShare: (text: string) => void = (_text: string): void => {};
  onAction: (action: string, messageId: string, text: string) => void =
    (_action: string, _messageId: string, _text: string): void => {};

  build() {
    ChatMessageView({
      message: this.row.message,
      showActions: this.row.showActions,
      onOpenLink: this.onOpenLink,
      onOpenSources: this.onOpenSources,
      onSelectText: this.onSelectText,
      onEdit: this.onEdit,
      onShare: this.onShare,
      onAction: this.onAction
    })
      .reuseId(this.row.message.role);
  }
}
