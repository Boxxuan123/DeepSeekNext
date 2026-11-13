import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';

export interface OfflineSpeechInputCallbacks {
  onPartial: (text: string) => void;
  onFinal: (text: string) => void;
  onComplete: () => void;
  onError: (message: string) => void;
  onLevel?: (level: number) => void;
}

/**
 * Feeds microphone PCM into the device's offline Chinese speech recognizer.
 * The service owns the capturer and recognizer lifecycle so a page can safely
 * stop recognition when it leaves the foreground.
 */
export class OfflineSpeechInput {
  private static readonly SAMPLE_RATE: number = 16000;
  private static readonly CHANNEL_COUNT: number = 1;
  private static readonly SAMPLE_BITS: number = 16;
  private static readonly AUDIO_CHUNK_BYTES: number = 1280;
  private static readonly LEVEL_INTERVAL_MS: number = 80;
  private static readonly MICROPHONE_PERMISSION: Permissions = 'ohos.permission.MICROPHONE';

  private engine: speechRecognizer.SpeechRecognitionEngine | undefined;
  private capturer: audio.AudioCapturer | undefined;
  private sessionId: string = '';
  private listening: boolean = false;
  private pendingAudio: Uint8Array = new Uint8Array(0);
  private callbacks: OfflineSpeechInputCallbacks | undefined;
  private cleanupTimer: number = -1;
  private lastLevelTime: number = 0;

  private readonly readDataCallback = (data: ArrayBuffer): void => {
    this.appendAudio(data);
  };

  async start(context: common.UIAbilityContext, callbacks: OfflineSpeechInputCallbacks): Promise<boolean> {
    if (this.listening) {
      return true;
    }
    this.callbacks = callbacks;
    this.clearCleanupTimer();
    await this.releaseResources();
    this.lastLevelTime = 0;

    if (!await this.requestMicrophonePermission(context)) {
      this.callbacks?.onError('未获得麦克风权限，无法使用语音输入');
      return false;
    }

    const sessionId: string = `voice-${Date.now()}`;
    try {
      const engine: speechRecognizer.SpeechRecognitionEngine = await speechRecognizer.createEngine({
        language: 'zh-CN',
        online: 1,
        extraParams: { locate: 'CN', recognizerMode: 'short' }
      });
      this.engine = engine;
      this.sessionId = sessionId;
      engine.setListener({
        onStart: (_id: string, _message: string): void => {},
        onEvent: (_id: string, _code: number, _message: string): void => {},
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult): void => {
          if (id !== this.sessionId || !result.result) {
            return;
          }
          if (result.isFinal || result.isLast) {
            this.callbacks?.onFinal(result.result);
          } else {
            this.callbacks?.onPartial(result.result);
          }
        },
        onComplete: (id: string, _message: string): void => {
          if (id === this.sessionId) {
            this.finishFromEngine();
          }
        },
        onError: (id: string, _errorCode: number, _message: string): void => {
          if (id === this.sessionId) {
            this.failFromEngine();
          }
        }
      });

      const capturer: audio.AudioCapturer = await audio.createAudioCapturer({
        streamInfo: {
          samplingRate: OfflineSpeechInput.SAMPLE_RATE,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        capturerInfo: {
          source: audio.SourceType.SOURCE_TYPE_MIC,
          capturerFlags: 0
        }
      });
      this.capturer = capturer;
      this.pendingAudio = new Uint8Array(0);
      capturer.on('readData', this.readDataCallback);
      engine.startListening({
        sessionId: sessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: OfflineSpeechInput.SAMPLE_RATE,
          soundChannel: OfflineSpeechInput.CHANNEL_COUNT,
          sampleBit: OfflineSpeechInput.SAMPLE_BITS
        }
      });
      await capturer.start();
      this.listening = true;
      return true;
    } catch (_) {
      await this.releaseResources();
      this.callbacks?.onError('离线语音输入启动失败，请检查系统麦克风权限');
      return false;
    }
  }

  async stop(): Promise<void> {
    const engine: speechRecognizer.SpeechRecognitionEngine | undefined = this.engine;
    const sessionId: string = this.sessionId;
    const shouldFinish: boolean = this.listening && engine !== undefined && sessionId.length > 0;
    this.listening = false;
    await this.releaseCapturer();
    this.pendingAudio = new Uint8Array(0);
    if (shouldFinish && engine !== undefined) {
      try {
        engine.finish(sessionId);
        this.scheduleEngineCleanup(engine, sessionId);
        return;
      } catch (_) {
        // Fall through to release the recognizer when finishing fails.
      }
    }
    this.releaseEngine(engine, sessionId);
  }

  async cancel(): Promise<void> {
    const engine: speechRecognizer.SpeechRecognitionEngine | undefined = this.engine;
    const sessionId: string = this.sessionId;
    this.listening = false;
    await this.releaseCapturer();
    this.pendingAudio = new Uint8Array(0);
    if (engine && sessionId.length > 0) {
      try {
        engine.cancel(sessionId);
      } catch (_) {
        // The recognizer may already have completed or been reclaimed.
      }
    }
    this.releaseEngine(engine, sessionId);
  }

  isListening(): boolean {
    return this.listening;
  }

  private async requestMicrophonePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const result = await manager.requestPermissionsFromUser(context, [OfflineSpeechInput.MICROPHONE_PERMISSION]);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (_) {
      return false;
    }
  }

  private appendAudio(data: ArrayBuffer): void {
    if (!this.listening || !this.engine || !this.sessionId || data.byteLength === 0) {
      return;
    }
    this.reportAudioLevel(data);
    const incoming: Uint8Array = new Uint8Array(data);
    const combined: Uint8Array = new Uint8Array(this.pendingAudio.length + incoming.length);
    combined.set(this.pendingAudio, 0);
    combined.set(incoming, this.pendingAudio.length);
    let offset: number = 0;
    while (combined.length - offset >= OfflineSpeechInput.AUDIO_CHUNK_BYTES) {
      const chunk: Uint8Array = combined.slice(offset, offset + OfflineSpeechInput.AUDIO_CHUNK_BYTES);
      try {
        this.engine.writeAudio(this.sessionId, chunk);
      } catch (_) {
        this.failFromEngine();
        return;
      }
      offset += OfflineSpeechInput.AUDIO_CHUNK_BYTES;
    }
    this.pendingAudio = combined.slice(offset);
  }

  private reportAudioLevel(data: ArrayBuffer): void {
    if (!this.callbacks?.onLevel || data.byteLength < 2) {
      return;
    }
    const now: number = Date.now();
    if (now - this.lastLevelTime < OfflineSpeechInput.LEVEL_INTERVAL_MS) {
      return;
    }
    this.lastLevelTime = now;
    const samples: DataView = new DataView(data);
    const count: number = Math.floor(data.byteLength / 2);
    let energy: number = 0;
    for (let index: number = 0; index < count; index += 1) {
      const sample: number = samples.getInt16(index * 2, true) / 32768;
      energy += sample * sample;
    }
    const rms: number = Math.sqrt(energy / count);
    // A perceptual curve keeps normal speaking levels visible without clipping the PCM.
    this.callbacks.onLevel(Math.min(1, Math.sqrt(rms) * 2));
  }

  private finishFromEngine(): void {
    if (!this.engine) {
      return;
    }
    this.listening = false;
    this.releaseCapturer();
    this.callbacks?.onComplete();
    this.scheduleEngineCleanup(this.engine, this.sessionId);
  }

  private failFromEngine(): void {
    this.listening = false;
    this.releaseCapturer();
    this.callbacks?.onError('离线语音识别失败，请稍后重试');
    this.releaseEngine(this.engine, this.sessionId);
  }

  private async releaseResources(): Promise<void> {
    this.listening = false;
    await this.releaseCapturer();
    this.releaseEngine(this.engine, this.sessionId);
    this.pendingAudio = new Uint8Array(0);
  }

  private async releaseCapturer(): Promise<void> {
    const capturer: audio.AudioCapturer | undefined = this.capturer;
    this.capturer = undefined;
    if (!capturer) {
      return;
    }
    try {
      capturer.off('readData', this.readDataCallback);
    } catch (_) {
      // The capturer may already be released by the platform.
    }
    try {
      await capturer.stop();
    } catch (_) {
      // Stopping an already stopped capturer is harmless during cleanup.
    }
    try {
      await capturer.release();
    } catch (_) {
      // Keep the original recognition result or error.
    }
  }

  private releaseEngine(engine: speechRecognizer.SpeechRecognitionEngine | undefined, sessionId: string): void {
    this.clearCleanupTimer();
    if (engine) {
      try {
        engine.shutdown();
      } catch (_) {
        // The speech service can already have reclaimed the engine.
      }
    }
    if (this.engine === engine) {
      this.engine = undefined;
      this.sessionId = sessionId === this.sessionId ? '' : this.sessionId;
    }
  }

  private scheduleEngineCleanup(engine: speechRecognizer.SpeechRecognitionEngine, sessionId: string): void {
    this.clearCleanupTimer();
    this.cleanupTimer = setTimeout(() => {
      if (this.engine === engine && this.sessionId === sessionId) {
        this.releaseEngine(engine, sessionId);
      }
    }, 1200);
  }

  private clearCleanupTimer(): void {
    if (this.cleanupTimer !== -1) {
      clearTimeout(this.cleanupTimer);
      this.cleanupTimer = -1;
    }
  }
}
