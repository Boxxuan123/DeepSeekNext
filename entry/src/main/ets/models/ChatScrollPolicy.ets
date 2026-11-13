export type ChatScrollSource = 'user' | 'programmatic' | 'edge';
export type ChatScrollActionKind = 'none' | 'align-question' | 'follow-bottom';

export interface ChatScrollAction {
  kind: ChatScrollActionKind;
  messageId: string;
  revision: number;
}

/** Scroll intent only. ArkUI owns measurements, layout callbacks and Scroller calls. */
export class ChatScrollPolicy {
  private following: boolean = false;
  private questionId: string = '';
  private userDirection: number = 0;
  private revision: number = 0;
  private bottomTolerance: number = 2;
  private movementEpsilon: number = 0.25;

  constructor(bottomToleranceVp: number = 2, movementEpsilonVp: number = 0.25) {
    if (Number.isFinite(bottomToleranceVp) && bottomToleranceVp >= 0) {
      this.bottomTolerance = bottomToleranceVp;
    }
    if (Number.isFinite(movementEpsilonVp) && movementEpsilonVp >= 0) {
      this.movementEpsilon = movementEpsilonVp;
    }
  }

  reset(): void {
    this.following = false;
    this.questionId = '';
    this.userDirection = 0;
    this.revision += 1;
  }

  /** Call before adding the new user/assistant rows. Sending never inherits sticky follow. */
  beginSend(userMessageId: string): void {
    this.reset();
    this.questionId = userMessageId.trim().length > 0 ? userMessageId : '';
  }

  /** Re-queue the current question after a viewport-only layout change. */
  requestQuestionAlignment(userMessageId: string): void {
    const normalized: string = userMessageId.trim();
    if (normalized.length > 0) {
      this.questionId = normalized;
    }
  }

  /** Native List offsets: positive moves toward the end; negative moves toward history. */
  willScroll(offsetVp: number, source: ChatScrollSource): void {
    this.userDirection = 0;
    if (source !== 'user' || !Number.isFinite(offsetVp) || offsetVp === 0) {
      return;
    }
    // A user's movement supersedes any deferred programmatic positioning.
    this.questionId = '';
    this.revision += 1;
    if (offsetVp < 0) {
      this.userDirection = -1;
      this.following = false;
      return;
    }
    if (Math.abs(offsetVp) <= this.movementEpsilon) {
      return;
    }
    this.userDirection = 1;
  }

  /**
   * Call after native scrolling with isAtEnd(), optionally using the visible last
   * item's bottom minus the viewport's content bottom (vp). A sample consumes
   * its willScroll intent so later layout/reach-end events cannot reuse it.
   */
  didScroll(atEnd: boolean, bottomDistanceVp: number = Number.NaN): void {
    const nearBottom: boolean = atEnd ||
      (Number.isFinite(bottomDistanceVp) && bottomDistanceVp <= this.bottomTolerance);
    if (this.userDirection > 0 && nearBottom) {
      this.following = true;
    }
    this.userDirection = 0;
  }

  /** Reach-end may come from initial layout or spring rebound, so it uses the same intent gate. */
  reachedEnd(): void {
    this.didScroll(true);
  }

  scrollStopped(): void {
    this.userDirection = 0;
  }

  /** The explicit "latest message" button opts into follow even though its scroll is programmatic. */
  jumpToLatest(): void {
    this.questionId = '';
    this.userDirection = 0;
    this.following = true;
    this.revision += 1;
  }

  isFollowing(): boolean {
    return this.following;
  }

  needsLayoutAction(): boolean {
    return this.questionId.length > 0 || this.following;
  }

  /** Read inside a coalesced post-layout callback, never once per received token. */
  nextLayoutAction(): ChatScrollAction {
    if (this.questionId.length > 0) {
      const messageId: string = this.questionId;
      this.questionId = '';
      return { kind: 'align-question', messageId, revision: this.revision };
    }
    return {
      kind: this.following ? 'follow-bottom' : 'none', messageId: '', revision: this.revision
    };
  }

  isCurrent(action: ChatScrollAction): boolean {
    return action.revision === this.revision;
  }

  /** Effective viewport excludes List padding/insets; the reply floor includes its entire row. */
  static replyMinimumHeight(viewportVp: number, userRowVp: number, gapVp: number = 0): number {
    if (![viewportVp, userRowVp, gapVp].every((value: number) => Number.isFinite(value) && value >= 0)) {
      return 0;
    }
    return Math.max(0, viewportVp - userRowVp - gapVp);
  }
}
