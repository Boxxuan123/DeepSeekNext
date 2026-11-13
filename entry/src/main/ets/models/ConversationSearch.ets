/** A snapshot of conversations already loaded by the native chat page. */
export interface ConversationSearchItem {
  id: string;
  title: string;
  preview: string;
  updatedAt: number;
  isDraft: boolean;
}

export interface ConversationSearchParams {
  items: ConversationSearchItem[];
}

export interface ConversationSearchSelection {
  selectedConversationId: string;
  selectionNonce: string;
}
