import { ConversationItem } from '../components/ConversationSidebar';
import { ChatMessage, ChatSource } from './ChatMessage';
import { ChatMessageSource } from './ChatMessageSource';
import { LocalDraft } from './ChatWorkspace';
import { ComposerAttachment } from './ComposerAttachment';

/** Shared observable values; request lifetimes and effects belong to the controllers. */
@Observed
export class ChatPageState {
  @Track sidebarVisible: boolean = false;
  // Recreated after returning from a pushed route so a native drawer scrim
  // interrupted during transition cannot remain composited over the home page.
  @Track drawerMounted: boolean = true;
  @Track searchTransitionActive: boolean = false;
  @Track draft: string = '';
  @Track deepThinking: boolean = false;
  @Track searchEnabled: boolean = true;
  @Track currentId: string = '';
  @Track remoteSelectedId: string = '';
  @Track drafts: LocalDraft[] = [];
  @Track accountLabel: string = '点击登录';
  @Track remoteConversations: ConversationItem[] = [];
  @Track accountAvatarUrl: string = '';
  @Track loggedIn: boolean = false;
  @Track sidebarLoading: boolean = false;
  @Track sidebarLoadingMore: boolean = false;
  @Track sidebarErrorText: string = '';
  @Track sidebarHasMore: boolean = false;
  @Track messages: ChatMessage[] = [];
  @Track chatLoading: boolean = false;
  @Track chatErrorText: string = '';
  @Track chatPartial: boolean = false;
  @Track chatTitle: string = '';
  @Track jumpToBottomVisible: boolean = false;
  @Track sourcesVisible: boolean = false;
  @Track activeSources: ChatSource[] = [];
  @Track selectedSourceId: string = '';
  @Track selectionVisible: boolean = false;
  @Track selectionText: string = '';
  @Track voiceMode: boolean = false;
  @Track voiceListening: boolean = false;
  @Track voicePreparing: boolean = false;
  @Track voiceCancelArmed: boolean = false;
  @Track voiceLevel: number = 0;
  @Track renameTitle: string = '';
  @Track sidebarMutationBusy: boolean = false;
  @Track messageSource: ChatMessageSource = new ChatMessageSource();
  @Track historyPositioning: boolean = false;
  @Track anchoredUserId: string = '';
  @Track anchoredAssistantId: string = '';
  @Track questionRowHeight: number = 0;
  @Track chatViewportHeight: number = 0;
  @Track activeCompletionId: string = '';
  @Track pendingAttachments: ComposerAttachment[] = [];
  @Track pickingAttachment: boolean = false;
  @Track pageVisible: boolean = false;
  @Track renameId: string = '';
}
