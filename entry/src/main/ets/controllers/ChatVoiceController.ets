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
  private voiceStartPending: boolean = false;
  private voiceHoldActive: boolean = false;
  private voiceHoldReleased: boolean = false;
  private draftVoiceHoldTimer: number = -1;
  private draftVoiceHoldActive: boolean = false;
  private voiceTouchStartY: number = -1;
  private voiceGestureCanceled: boolean = false;
  private readonly voiceCancelThreshold: number = 80;
  private voiceDiscardOnComplete: boolean = false;
  private voiceText: string = '';
  private readonly voiceInput: OfflineSpeechInput = new OfflineSpeechInput();

  constructor(state: ChatPageState, uiContext: UIContext, actions: ChatVoiceActions) {
    this.state = state;
    this.uiContext = uiContext;
    this.actions = actions;
  }

  toggleVoiceMode(): void {
    if (this.voiceStartPending || this.state.voiceListening) {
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
      if (this.draftVoiceHoldActive || this.voiceHoldActive || this.voiceStartPending) {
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

  private async startVoiceHold(): Promise<void> {
    if (this.voiceHoldActive || this.voiceStartPending || this.state.voiceListening ||
      this.state.chatLoading || this.state.sidebarMutationBusy || this.actions.attachmentsBusy()) {
      return;
    }
    this.uiContext.getFocusController().clearFocus();
    this.voiceHoldActive = true;
    this.voiceHoldReleased = false;
    this.voiceDiscardOnComplete = false;
    this.state.voiceListening = true;
    this.state.voiceCancelArmed = false;
    this.state.voiceLevel = 0;
    this.voiceText = '';
    this.voiceStartPending = true;
    try {
      const context = this.uiContext.getHostContext() as common.UIAbilityContext;
      const started: boolean = await this.voiceInput.start(context, {
        onLevel: (level: number): void => {
          if (this.state.voiceListening) {
            this.state.voiceLevel = level;
          }
        },
        onPartial: (text: string): void => {
          if (text.trim().length > 0) {
            this.voiceText = text.slice(0, 20000);
          }
        },
        onFinal: (text: string): void => {
          this.voiceText = text.slice(0, 20000);
        },
        onComplete: (): void => {
          this.finishVoiceRecognition();
        },
        onError: (message: string): void => {
          this.state.voiceListening = false;
          this.voiceStartPending = false;
          this.voiceHoldActive = false;
          this.voiceText = '';
          this.actions.notify(message);
        }
      });
      if (started && (!this.state.pageVisible || this.voiceHoldReleased)) {
        this.state.voiceListening = false;
        await this.voiceInput.stop();
      }
    } finally {
      this.voiceStartPending = false;
    }
  }

  private endVoiceHold(): void {
    if (!this.voiceHoldActive) {
      return;
    }
    this.voiceHoldActive = false;
    this.voiceHoldReleased = true;
    const wasListening: boolean = this.state.voiceListening;
    this.state.voiceListening = false;
    this.state.voiceCancelArmed = false;
    if (this.voiceStartPending) {
      return;
    }
    if (wasListening) {
      this.voiceInput.stop();
    }
  }

  private cancelVoiceHold(): void {
    if (!this.voiceHoldActive && !this.voiceStartPending && !this.state.voiceListening) {
      this.endVoiceTouch();
      return;
    }
    this.voiceDiscardOnComplete = true;
    this.state.voiceListening = false;
    this.voiceHoldActive = false;
    this.voiceHoldReleased = true;
    this.voiceStartPending = false;
    this.state.voiceCancelArmed = false;
    this.voiceText = '';
    this.voiceInput.cancel();
    this.actions.notify('已取消语音输入');
  }

  private finishVoiceRecognition(): void {
    this.state.voiceListening = false;
    this.voiceStartPending = false;
    this.voiceHoldActive = false;
    this.state.voiceCancelArmed = false;
    this.voiceTouchStartY = -1;
    const text: string = this.voiceText.trim();
    const discard: boolean = this.voiceDiscardOnComplete;
    this.voiceText = '';
    if (discard) {
      this.voiceDiscardOnComplete = false;
      return;
    }
    if (text.length === 0) {
      this.actions.notify('没有识别到语音内容');
      return;
    }
    this.actions.sendMessage(text);
  }

  stopVoiceInput(): void {
    this.clearDraftVoiceHoldTimer();
    this.draftVoiceHoldActive = false;
    this.voiceTouchStartY = -1;
    this.voiceGestureCanceled = false;
    this.state.voiceCancelArmed = false;
    this.voiceDiscardOnComplete = true;
    this.voiceStartPending = false;
    this.voiceHoldActive = false;
    this.voiceHoldReleased = true;
    this.state.voiceListening = false;
    if (this.voiceInput.isListening()) {
      this.voiceInput.stop();
    }
    this.voiceText = '';
  }
}
