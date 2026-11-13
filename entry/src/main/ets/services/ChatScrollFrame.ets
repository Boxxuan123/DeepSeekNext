import { FrameCallback } from '@kit.ArkUI';

/** Runs a coalesced scroll adjustment after native layout has measured the rows. */
export class ChatScrollFrame extends FrameCallback {
  private action: () => void;

  constructor(action: () => void) {
    super();
    this.action = action;
  }

  onFrame(_frameTimeInNano: number): void {
    this.action();
  }

  onIdle(_timeLeftInNano: number): void {}
}
