import { ChatMessage } from './ChatMessage';

/** Stable row identity with observable snapshots for LazyForEach. */
@Observed
export class ChatMessageState {
  message: ChatMessage;
  showActions: boolean;

  constructor(message: ChatMessage, showActions: boolean) {
    this.message = message;
    this.showActions = showActions;
  }
}
