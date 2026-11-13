export type ChatMessageRole = 'user' | 'assistant';
export type ChatMessageStatus = 'complete' | 'streaming' | 'interrupted' | 'error';
export type ChatAttachmentStatus = 'ready' | 'processing' | 'error';
export type ChatMessageFeedback = 'like' | 'dislike';

export interface ChatSource {
  /** citation:N and reference:N use separate namespaces. */
  id: string;
  title: string;
  url: string;
  snippet: string;
  siteName?: string;
  date?: string;
}

export interface ChatAttachment {
  id: string;
  name: string;
  mimeType: string;
  size: number;
  status: ChatAttachmentStatus;
  /** Picker URI for this device's current session; never sent to the server. */
  previewUri?: string;
}

export interface ChatMessage {
  id: string;
  role: ChatMessageRole;
  content: string;
  reasoning: string;
  sources: ChatSource[];
  searchQueries: string[];
  attachments: ChatAttachment[];
  status: ChatMessageStatus;
  /** Local feedback state; the provider has no feedback endpoint in this client yet. */
  feedback?: ChatMessageFeedback;
  reasoningSeconds?: number;
  errorText?: string;
}
