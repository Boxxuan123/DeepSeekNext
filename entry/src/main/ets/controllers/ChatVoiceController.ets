import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { ChatPageState } from '../models/ChatPageState';
import { OfflineSpeechInput } from '../services/OfflineSpeechInput';

export interface ChatVoiceActions {
  notify: (message: string) => void;
  sendMessage: (text: string) => void;
  attachmentsBusy: () => boolean;
}

/** Owns the hold-to-talk gesture and recognizer session without changing page behavior. */
export class ChatVoiceController {
  private state: ChatPageState;
  private uiContext: UIContext;
  private actions: ChatVoiceActions;
  private draftVoiceHoldTimer: number = -1;
  private draftVoiceHoldActive: boolean = false;
  private voiceTouchStartY: number = -1;
  private voiceGestureCanceled: boolean = false;
  private readonly voiceCancelThreshold: number = 80;
  private voiceInput: OfflineSpeechInput | undefined;

  constructor(state: ChatPageState, uiContext: UIContext, actions: ChatVoiceActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.actions = actions;
  }

  toggleVoiceMode(): void {
    if (this.voiceInput) {
      return;
    }
    this.uiContext.getFocusController().clearFocus();
    this.state.voiceMode = !this.state.voiceMode;
  }

  private touchDisplayY(event: TouchEvent): number {
    const points = event.touches.length > 0 ? event.touches : event.changedTouches;
    return points.length > 0 ? points[0].displayY : -1;
  }

  private beginVoiceTouch(event: TouchEvent): void {
    this.voiceTouchStartY = this.touchDisplayY(event);
    this.voiceGestureCanceled = false;
    this.state.voiceCancelArmed = false;
  }

  private updateVoiceTouch(event: TouchEvent): void {
    if (this.voiceTouchStartY < 0) {
      return;
    }
    const currentY: number = this.touchDisplayY(event);
    if (currentY < 0) {
      return;
    }
    const canceled: boolean = this.voiceTouchStartY - currentY >= this.voiceCancelThreshold;
    if (canceled === this.state.voiceCancelArmed) {
      return;
    }
    this.uiContext.animateTo({ duration: 120, curve: Curve.EaseInOut }, () => {
      this.state.voiceCancelArmed = canceled;
    });
    this.voiceGestureCanceled = canceled;
  }

  private endVoiceTouch(): void {
    this.voiceTouchStartY = -1;
    this.voiceGestureCanceled = false;
    this.state.voiceCancelArmed = false;
  }

  handleDraftTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.beginVoiceTouch(event);
      this.clearDraftVoiceHoldTimer();
      this.draftVoiceHoldActive = false;
      if (this.state.voiceMode || this.state.draft.trim().length > 0 || this.state.pendingAttachments.length > 0 ||
        this.state.chatLoading || this.state.sidebarMutationBusy || this.actions.attachmentsBusy()) {
        return;
      }
      this.draftVoiceHoldTimer = setTimeout(() => {
        this.draftVoiceHoldTimer = -1;
        if (this.voiceGestureCanceled) {
          return;
        }
        this.draftVoiceHoldActive = true;
        this.startVoiceHold();
      }, 500);
      return;
    }
    if (event.type === TouchType.Move) {
      if (this.draftVoiceHoldActive || this.state.voiceListening) {
        this.updateVoiceTouch(event);
      }
      return;
    }
    if (event.type === TouchType.Cancel) {
      this.clearDraftVoiceHoldTimer();
      this.draftVoiceHoldActive = false;
      this.cancelVoiceHold();
      this.endVoiceTouch();
      return;
    }
    if (event.type === TouchType.Up) {
      this.updateVoiceTouch(event);
      this.clearDraftVoiceHoldTimer();
      if (this.draftVoiceHoldActive) {
        this.draftVoiceHoldActive = false;
        if (this.voiceGestureCanceled) {
          this.cancelVoiceHold();
        } else {
          this.endVoiceHold();
        }
      }
      this.endVoiceTouch();
    }
  }

  handleVoiceTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.beginVoiceTouch(event);
      this.startVoiceHold();
      return;
    }
    if (event.type === TouchType.Move) {
      this.updateVoiceTouch(event);
      return;
    }
    if (event.type === TouchType.Cancel) {
      this.cancelVoiceHold();
      this.endVoiceTouch();
      return;
    }
    if (event.type === TouchType.Up) {
      this.updateVoiceTouch(event);
      if (this.voiceGestureCanceled) {
        this.cancelVoiceHold();
      } else {
        this.endVoiceHold();
      }
      this.endVoiceTouch();
    }
  }

  private clearDraftVoiceHoldTimer(): void {
    if (this.draftVoiceHoldTimer !== -1) {
      clearTimeout(this.draftVoiceHoldTimer);
      this.draftVoiceHoldTimer = -1;
    }
  }

  private startVoiceHold(): void {
    if (this.voiceInput || !this.state.pageVisible || this.state.chatLoading ||
      this.state.sidebarMutationBusy || this.actions.attachmentsBusy()) {
      return;
    }
    this.uiContext.getFocusController().clearFocus();
    const input = new OfflineSpeechInput();
    this.voiceInput = input;
    this.state.voicePreparing = true;
    this.state.voiceListening = true;
    this.state.voiceCancelArmed = false;
    this.state.voiceLevel = 0;

    // Partial results revise one clause. Only final clauses become a stable
    // prefix. Some engines also repeat that prefix in their last result.
    let confirmed: string = '';
    let partial: string = '';
    const transcript = (text: string): string =>
      (text.startsWith(confirmed) ? text : confirmed + text).slice(0, 20000);
    const context = this.uiContext.getHostContext() as common.UIAbilityContext;
    input.start(context, {
      onRecording: (): void => {
        if (this.voiceInput === input) {
          this.state.voicePreparing = false;
        }
      },
      onLevel: (level: number): void => {
        if (this.voiceInput === input && this.state.voiceListening) {
          this.state.voiceLevel = level;
        }
      },
      onPartial: (text: string): void => {
        if (text.trim().length > 0) {
          partial = text;
        }
      },
      onFinal: (text: string): void => {
        if (text.trim().length > 0) {
          confirmed = transcript(text);
          partial = '';
        }
      },
      onComplete: (): void => {
        if (this.voiceInput !== input) {
          return;
        }
        this.resetVoiceHold();
        const text: string = transcript(partial).trim();
        if (text.length > 0) {
          this.actions.sendMessage(text);
        } else {
          this.actions.notify('没有识别到语音内容');
        }
      },
      onError: (message: string): void => {
        if (this.voiceInput === input) {
          this.resetVoiceHold();
          this.actions.notify(message);
        }
      }
    });
  }

  private endVoiceHold(): void {
    if (!this.state.voiceListening) {
      return;
    }
    this.state.voiceListening = false;
    this.state.voicePreparing = false;
    this.state.voiceCancelArmed = false;
    this.voiceInput?.stop();
  }

  private cancelVoiceHold(): void {
    if (this.state.voiceListening) {
      this.stopVoiceInput();
      this.actions.notify('已取消语音输入');
    }
  }

  private resetVoiceHold(): void {
    this.voiceInput = undefined;
    this.state.voicePreparing = false;
    this.state.voiceListening = false;
    this.draftVoiceHoldActive = false;
    this.endVoiceTouch();
  }

  stopVoiceInput(): void {
    this.clearDraftVoiceHoldTimer();
    const input = this.voiceInput;
    this.resetVoiceHold();
    input?.cancel();
  }
}
