export interface LocalDraft {
  id: string;
  title: string;
  updatedAt: number;
  isDraft: boolean;
  text: string;
  deepThinking: boolean;
  searchEnabled: boolean;
}

export interface ChatWorkspace {
  currentId: string;
  drafts: LocalDraft[];
  deepThinking: boolean;
  searchEnabled: boolean;
}
