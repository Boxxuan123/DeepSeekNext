import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';

export interface OfflineSpeechInputCallbacks {
  onRecording: () => void;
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
  private readonly sessionId: string = `voice-${Date.now()}`;
  private stopped: boolean = false;
  private closed: boolean = false;
  private engineReady: boolean = false;
  private microphoneReady: boolean = false;
  private pendingAudio: Uint8Array = new Uint8Array(0);
  private chunks: Uint8Array[] = [];
  private callbacks: OfflineSpeechInputCallbacks | undefined;
  private timeout: number = -1;
  private drainTimer: number = -1;
  private lastLevelTime: number = 0;

  private readonly readDataCallback = (data: ArrayBuffer): void => {
    if (!this.closed && !this.stopped && data.byteLength > 0) {
      this.appendAudio(data);
    }
  };

  // Each press owns a separate instance, including its pending native promises.
  async start(context: common.UIAbilityContext, callbacks: OfflineSpeechInputCallbacks): Promise<void> {
    this.callbacks = callbacks;
    if (!canIUse('SystemCapability.Multimedia.Audio.Core') || !canIUse('SystemCapability.Multimedia.Audio.Capturer')) {
      this.fail('当前设备不支持麦克风录音');
      return;
    }
    if (!await this.requestMicrophonePermission(context)) {
      this.fail('未获得麦克风权限，无法使用语音输入');
      return;
    }
    if (this.closed) {
      return;
    }
    this.timeout = setTimeout(() => this.fail('离线语音输入启动超时，请重试'), 8000);
    try {
      const capture = audio.createAudioCapturer({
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
      this.startEngine();
      const capturer = await capture;
      if (this.closed) {
        await capturer.release();
        return;
      }
      this.capturer = capturer;
      // readData may arrive before start() resolves or before CoreSpeechKit
      // calls onStart. Copy those first frames while the input buffer is valid.
      capturer.on('readData', this.readDataCallback);
      await capturer.start();
      if (!this.closed && !this.stopped) {
        this.microphoneReady = true;
        if (this.engineReady) {
          clearTimeout(this.timeout);
        }
        this.callbacks?.onRecording();
      }
    } catch (_) {
      this.fail('麦克风启动失败，请检查系统麦克风权限');
    }
  }

  private async startEngine(): Promise<void> {
    try {
      const engine: speechRecognizer.SpeechRecognitionEngine = await speechRecognizer.createEngine({
        language: 'zh-CN',
        online: 1,
        extraParams: { locate: 'CN', recognizerMode: 'short' }
      });
      if (this.closed) {
        engine.shutdown();
        return;
      }
      this.engine = engine;
      engine.setListener({
        onStart: (id: string, _message: string): void => {
          if (this.closed || id !== this.sessionId || this.engineReady) {
            return;
          }
          if (this.microphoneReady || this.stopped) {
            clearTimeout(this.timeout);
          }
          this.engineReady = true;
          this.drainAudio();
        },
        onEvent: (_id: string, _code: number, _message: string): void => {},
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult): void => {
          if (this.closed || id !== this.sessionId || !result.result) {
            return;
          }
          if (result.isFinal || result.isLast) {
            this.callbacks?.onFinal(result.result);
          } else {
            this.callbacks?.onPartial(result.result);
          }
        },
        onComplete: (id: string, _message: string): void => {
          if (!this.closed && id === this.sessionId) {
            this.close(false);
            this.callbacks?.onComplete();
          }
        },
        onError: (id: string, _code: number, _message: string): void => {
          if (id === this.sessionId) {
            this.fail('离线语音识别失败，请稍后重试');
          }
        }
      });
      engine.startListening({
        sessionId: this.sessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: OfflineSpeechInput.SAMPLE_RATE,
          soundChannel: OfflineSpeechInput.CHANNEL_COUNT,
          sampleBit: OfflineSpeechInput.SAMPLE_BITS
        }
      });
    } catch (_) {
      this.fail('离线语音输入启动失败，请稍后重试');
    }
  }

  stop(): void {
    if (this.closed || this.stopped) {
      return;
    }
    if (!this.capturer) {
      this.fail('录音时间太短，请在麦克风就绪后说话');
      return;
    }
    this.stopped = true;
    if (this.engineReady) {
      clearTimeout(this.timeout);
    }
    this.releaseCapturer();
    if (this.pendingAudio.length > 0) {
      const last: Uint8Array = new Uint8Array(OfflineSpeechInput.AUDIO_CHUNK_BYTES);
      last.set(this.pendingAudio);
      this.chunks.push(last);
      this.pendingAudio = new Uint8Array(0);
    }
    this.drainAudio();
  }

  cancel(): void {
    this.close(true);
  }

  private async requestMicrophonePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const tokenId: number = context.applicationInfo.accessTokenId;
      if (tokenId > 0 && manager.checkAccessTokenSync(tokenId, OfflineSpeechInput.MICROPHONE_PERMISSION) ===
        abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
      const result = await manager.requestPermissionsFromUser(context, [OfflineSpeechInput.MICROPHONE_PERMISSION]);
      return result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (_) {
      return false;
    }
  }

  private appendAudio(data: ArrayBuffer): void {
    this.reportAudioLevel(data);
    const incoming: Uint8Array = new Uint8Array(data);
    const combined: Uint8Array = new Uint8Array(this.pendingAudio.length + incoming.length);
    combined.set(this.pendingAudio, 0);
    combined.set(incoming, this.pendingAudio.length);
    let offset: number = 0;
    while (combined.length - offset >= OfflineSpeechInput.AUDIO_CHUNK_BYTES) {
      this.chunks.push(combined.slice(offset, offset + OfflineSpeechInput.AUDIO_CHUNK_BYTES));
      offset += OfflineSpeechInput.AUDIO_CHUNK_BYTES;
    }
    this.pendingAudio = combined.slice(offset);
    this.drainAudio();
  }

  private drainAudio(): void {
    if (this.closed || !this.engineReady || !this.engine || this.drainTimer !== -1) {
      return;
    }
    try {
      const chunk = this.chunks.shift();
      if (chunk) {
        this.engine.writeAudio(this.sessionId, chunk);
        if (this.closed) {
          return;
        }
        // Play the startup backlog in 40 ms PCM frames instead of bursting it
        // into the recognizer or discarding it when the finger is released.
        if (this.chunks.length > 0) {
          this.drainTimer = setTimeout(() => {
            this.drainTimer = -1;
            this.drainAudio();
          }, 40);
          return;
        }
      }
      if (this.stopped) {
        this.timeout = setTimeout(() => this.fail('离线语音识别超时，请重试'), 5000);
        this.engine.finish(this.sessionId);
      }
    } catch (_) {
      this.fail('离线语音识别失败，请稍后重试');
    }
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

  private fail(message: string): void {
    if (!this.closed) {
      this.close(true);
      this.callbacks?.onError(message);
    }
  }

  private close(cancel: boolean): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    clearTimeout(this.timeout);
    clearTimeout(this.drainTimer);
    this.chunks = [];
    this.pendingAudio = new Uint8Array(0);
    this.releaseCapturer();
    const engine = this.engine;
    this.engine = undefined;
    if (engine) {
      if (cancel) {
        try {
          engine.cancel(this.sessionId);
        } catch (_) {
          // The engine may still be starting or have already completed.
        }
      }
      try {
        engine.shutdown();
      } catch (_) {
        // The speech service may have already reclaimed the engine.
      }
    }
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
}
