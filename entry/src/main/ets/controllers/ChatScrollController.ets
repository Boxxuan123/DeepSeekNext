import { UIContext } from '@kit.ArkUI';
import { ChatMessage } from '../models/ChatMessage';
import { ChatPageState } from '../models/ChatPageState';
import { ChatScrollAction, ChatScrollPolicy } from '../models/ChatScrollPolicy';
import { ChatScrollFrame } from '../services/ChatScrollFrame';

/** Owns List positioning and keyboard-resize correction for the conversation. */
export class ChatScrollController {
  readonly scroller: Scroller = new Scroller();
  readonly policy: ChatScrollPolicy = new ChatScrollPolicy();
  private state: ChatPageState;
  private uiContext: UIContext;
  private scrollFramePending: boolean = false;
  private scrollGeneration: number = 0;
  private pendingQuestionAction: ChatScrollAction | undefined;
  private questionAlignmentActive: boolean = false;
  private questionAlignmentUntil: number = 0;

  constructor(state: ChatPageState, uiContext: UIContext) {
    this.state = state;
    this.uiContext = uiContext;
  }

  beginSend(userId: string, assistantId: string): void {
    this.state.anchoredUserId = userId;
    this.state.anchoredAssistantId = assistantId;
    this.state.questionRowHeight = 0;
    this.pendingQuestionAction = undefined;
    this.questionAlignmentActive = true;
    this.questionAlignmentUntil = Date.now() + 1500;
    this.policy.beginSend(userId);
  }

  reachedEnd(): void {
    this.policy.reachedEnd();
    this.state.jumpToBottomVisible = false;
  }

  scrollStopped(): void {
    this.policy.scrollStopped();
  }

  reset(): void {
    this.state.historyPositioning = false;
    this.policy.reset();
    this.scrollGeneration += 1;
    this.scrollFramePending = false;
    this.pendingQuestionAction = undefined;
    this.questionAlignmentActive = false;
    this.questionAlignmentUntil = 0;
    this.state.anchoredUserId = '';
    this.state.anchoredAssistantId = '';
    this.state.questionRowHeight = 0;
  }

  queue(): void {
    if (this.scrollFramePending || !this.state.pageVisible ||
      (!this.policy.needsLayoutAction() && !this.pendingQuestionAction)) {
      return;
    }
    this.scrollFramePending = true;
    const generation: number = this.scrollGeneration;
    this.uiContext.postFrameCallback(new ChatScrollFrame(() => {
      if (generation !== this.scrollGeneration) {
        return;
      }
      this.scrollFramePending = false;
      if (!this.state.pageVisible) {
        return;
      }
      let action: ChatScrollAction = this.policy.nextLayoutAction();
      if (action.kind === 'none' && this.pendingQuestionAction && this.state.questionRowHeight > 0) {
        action = this.pendingQuestionAction;
      }
      if (!this.policy.isCurrent(action)) {
        this.pendingQuestionAction = undefined;
        return;
      }
      try {
        if (action.kind === 'align-question') {
          const index: number = this.state.messages.findIndex((message: ChatMessage) => message.id === action.messageId);
          if (index >= 0) {
            // The first jump also constructs a target outside LazyForEach's cache.
            this.pendingQuestionAction = this.state.questionRowHeight > 0 ? undefined : action;
            this.scroller.scrollToIndex(index + (this.state.chatPartial ? 1 : 0), false, ScrollAlign.START);
          }
        } else if (action.kind === 'follow-bottom') {
          this.scroller.scrollEdge(Edge.Bottom);
        }
      } catch (_) {
        this.pendingQuestionAction = undefined;
      }
    }));
  }

  replyMinimumHeight(id: string): number {
    return id === this.state.anchoredAssistantId ?
      ChatScrollPolicy.replyMinimumHeight(Math.max(0, this.state.chatViewportHeight - 32), this.state.questionRowHeight, 24) : 0;
  }

  messageAreaChanged(id: string, oldArea: Area, area: Area): void {
    const height: number = Number(area.height);
    if (!Number.isFinite(height) || height <= 0) {
      return;
    }
    this.refreshLatestButton();
    if (id === this.state.anchoredUserId && Math.abs(this.state.questionRowHeight - height) > 0.5) {
      this.state.questionRowHeight = height;
      this.queue();
    } else if (id === this.state.anchoredAssistantId && Math.abs(Number(oldArea.height) - height) > 0.5) {
      // Includes streamed text, expanded reasoning and decoded formula images.
      this.queue();
    }
  }

  chatViewportChanged(area: Area): void {
    const height: number = Number(area.height);
    if (Number.isFinite(height) && Math.abs(this.state.chatViewportHeight - height) > 0.5) {
      this.state.chatViewportHeight = height;
      if (this.questionAlignmentActive && Date.now() > this.questionAlignmentUntil) {
        this.questionAlignmentActive = false;
      }
      if (this.questionAlignmentActive && this.state.anchoredUserId.length > 0 && !this.state.historyPositioning) {
        // Keyboard RESIZE changes the viewport after the first alignment. Requeue
        // the same anchor so the question remains at the viewport start.
        this.policy.requestQuestionAlignment(this.state.anchoredUserId);
      }
      this.refreshLatestButton();
      this.queue();
    }
  }

  beforeChatScroll(offset: number, source: ScrollSource): void {
    const user: boolean = source === ScrollSource.DRAG || source === ScrollSource.FLING ||
      source === ScrollSource.OTHER_USER_INPUT || source === ScrollSource.SCROLL_BAR ||
      source === ScrollSource.SCROLL_BAR_FLING;
    if ((source === ScrollSource.DRAG || source === ScrollSource.FLING ||
      source === ScrollSource.SCROLL_BAR || source === ScrollSource.SCROLL_BAR_FLING) &&
      Number.isFinite(offset) && offset !== 0) {
      // A real drag takes control away from the post-IME correction window.
      this.questionAlignmentActive = false;
    }
    this.policy.willScroll(offset, user ? 'user' : source === ScrollSource.EDGE_EFFECT ? 'edge' : 'programmatic');
    if (this.pendingQuestionAction && !this.policy.isCurrent(this.pendingQuestionAction)) {
      this.pendingQuestionAction = undefined;
    }
  }

  afterChatScroll(): void {
    const atEnd: boolean = this.scroller.isAtEnd();
    let distance: number = Number.NaN;
    try {
      const last: number = this.state.messages.length - 1 + (this.state.chatPartial ? 1 : 0);
      if (last >= 0) {
        const rect: RectResult = this.scroller.getItemRect(last);
        if (rect.height > 0 && rect.width > 0) {
          distance = Math.max(0, rect.y + rect.height - (this.state.chatViewportHeight - 20));
        }
      }
    } catch (_) {
      // isAtEnd handles an end row that has not been constructed by LazyForEach.
    }
    this.policy.didScroll(atEnd, distance);
    this.state.jumpToBottomVisible = this.state.messages.length > 0 && !atEnd;
  }

  refreshLatestButton(): void {
    try {
      this.state.jumpToBottomVisible = this.state.messages.length > 0 && !this.scroller.isAtEnd();
    } catch (_) {
      // The List may not yet have its first native layout.
    }
  }

  jumpToLatest(): void {
    this.pendingQuestionAction = undefined;
    this.policy.jumpToLatest();
    this.queue();
  }
}
