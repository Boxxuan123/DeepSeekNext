export type ComposerAttachmentPhase = 'waiting' | 'reading' | 'sending' | 'processing' | 'ready' | 'error';

export interface ComposerAttachment {
  id: string;
  fileId: string;
  uri: string;
  name: string;
  mimeType: string;
  size: number;
  phase: ComposerAttachmentPhase;
  progress: number;
  errorText: string;
}
