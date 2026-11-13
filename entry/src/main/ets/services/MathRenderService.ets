import { webview } from '@kit.ArkWeb';
import { fileIo as fs } from '@kit.CoreFileKit';

export interface MathRenderResult {
  uri: string;
  width: number;
  height: number;
  error: boolean;
  byteSize?: number;
}

interface MathPacket {
  id: string;
  svg: string;
  widthEm: number;
  heightEm: number;
  error: boolean;
}

interface MathRequest {
  owner: number;
  key: string;
  fontSize: number;
  resolve: (result: MathRenderResult) => void;
  timer: number;
}

interface MathWaiting {
  resolve: (ready: boolean) => void;
  timer: number;
}

interface MathHostEntry {
  controller: webview.WebviewController;
  directory: string;
}

/** A single local typesetter; every visible formula is a native SVG image. */
export class MathRenderService {
  private static controller: webview.WebviewController | undefined;
  private static directory: string = '';
  private static ready: boolean = false;
  private static serial: number = 0;
  private static generation: number = 0;
  private static waiting: MathWaiting[] = [];
  private static requests: Map<string, MathRequest> = new Map();
  private static cache: Map<string, MathRenderResult> = new Map();
  private static inFlight: Map<string, Promise<MathRenderResult>> = new Map();
  private static cleaned: boolean = false;
  private static ownerSerial: number = 0;
  private static activeOwner: number = 0;
  private static hosts: Map<number, MathHostEntry> = new Map();
  private static queue: Promise<void> = Promise.resolve();
  private static generatedFiles: Set<string> = new Set();
  private static generatedBytes: number = 0;

  static createOwner(): number {
    return ++MathRenderService.ownerSerial;
  }

  static attach(controller: webview.WebviewController, cacheDir: string, owner: number): void {
    MathRenderService.controller = controller;
    MathRenderService.directory = `${cacheDir}/math-render`;
    MathRenderService.activeOwner = owner;
    MathRenderService.hosts.set(owner, { controller, directory: MathRenderService.directory });
    try {
      fs.mkdirSync(MathRenderService.directory, true);
    } catch (_) {
      // Existing cache directories do not need to be created again.
    }
    if (!MathRenderService.cleaned) {
      MathRenderService.cleaned = true;
      try {
        fs.listFileSync(MathRenderService.directory).forEach((name: string) => {
          if (/^\d+-\d+-\d+\.svg$/.test(name)) {
            fs.unlinkSync(`${MathRenderService.directory}/${name}`);
          }
        });
      } catch (_) {
        // The cache is disposable; a failed cleanup must not affect rendering.
      }
    }
    MathRenderService.ready = true;
    MathRenderService.waiting.forEach((item: MathWaiting) => {
      clearTimeout(item.timer);
      item.resolve(true);
    });
    MathRenderService.waiting = [];
  }

  static detach(owner: number): void {
    MathRenderService.hosts.delete(owner);
    MathRenderService.requests.forEach((request: MathRequest, id: string) => {
      if (request.owner === owner) {
        clearTimeout(request.timer);
        MathRenderService.requests.delete(id);
        request.resolve(MathRenderService.failure());
      }
    });
    if (owner !== MathRenderService.activeOwner) {
      return;
    }
    const remaining: number[] = Array.from(MathRenderService.hosts.keys());
    if (remaining.length > 0) {
      const previous: number = remaining[remaining.length - 1];
      const host = MathRenderService.hosts.get(previous);
      if (host) {
        MathRenderService.controller = host.controller;
        MathRenderService.directory = host.directory;
        MathRenderService.activeOwner = previous;
        return;
      }
    }
    MathRenderService.generation += 1;
    MathRenderService.activeOwner = 0;
    MathRenderService.controller = undefined;
    MathRenderService.ready = false;
    MathRenderService.waiting.forEach((item: MathWaiting) => {
      clearTimeout(item.timer);
      item.resolve(false);
    });
    MathRenderService.waiting = [];
    MathRenderService.requests.forEach((request: MathRequest) => {
      clearTimeout(request.timer);
      request.resolve(MathRenderService.failure());
    });
    MathRenderService.requests.clear();
    MathRenderService.inFlight.clear();
    MathRenderService.cache.clear();
    MathRenderService.generatedFiles.forEach((path: string) => {
      try {
        fs.unlinkSync(path);
      } catch (_) {
        // Cache cleanup is best effort after all visible formula owners close.
      }
    });
    MathRenderService.generatedFiles.clear();
    MathRenderService.generatedBytes = 0;
  }

  static render(latex: string, display: boolean, fontSize: number): Promise<MathRenderResult> {
    return MathRenderService.enqueue(latex, display, fontSize, 0);
  }

  /** Read an already written SVG synchronously before a native Text is first laid out. */
  static getCached(latex: string, display: boolean, fontSize: number): MathRenderResult | undefined {
    return MathRenderService.cache.get(`${display}|${fontSize}|${latex}`);
  }

  /** Preparation has one absolute deadline, including time spent behind other work. */
  static renderBefore(latex: string, display: boolean, fontSize: number,
    deadline: number): Promise<MathRenderResult> {
    if (!Number.isFinite(deadline) || deadline <= Date.now()) {
      return Promise.resolve(MathRenderService.getCached(latex, display, fontSize) ?? MathRenderService.failure());
    }
    const pending: Promise<MathRenderResult> = MathRenderService.enqueue(latex, display, fontSize, deadline);
    return new Promise<MathRenderResult>((resolve) => {
      const timer = setTimeout(() => resolve(MathRenderService.failure()), Math.max(1, deadline - Date.now()));
      pending.then((result: MathRenderResult) => {
        clearTimeout(timer);
        resolve(result);
      }, () => {
        clearTimeout(timer);
        resolve(MathRenderService.failure());
      });
    });
  }

  private static enqueue(latex: string, display: boolean, fontSize: number,
    deadline: number): Promise<MathRenderResult> {
    if (latex.length === 0 || latex.length > 6000 || !Number.isFinite(fontSize) || fontSize < 8 || fontSize > 64) {
      return Promise.resolve(MathRenderService.failure());
    }
    const key: string = `${display}|${fontSize}|${latex}`;
    const cached = MathRenderService.cache.get(key);
    if (cached) {
      return Promise.resolve(cached);
    }
    const active = MathRenderService.inFlight.get(key);
    if (active) {
      return active;
    }
    const generation: number = MathRenderService.generation;
    const pending: Promise<MathRenderResult> = MathRenderService.queue.then(() => {
      if (generation !== MathRenderService.generation || MathRenderService.generatedFiles.size >= 512 ||
        (deadline > 0 && Date.now() >= deadline)) {
        return MathRenderService.failure();
      }
      return MathRenderService.perform(key, latex, display, fontSize, deadline);
    });
    // Normal rendering starts its timeout at dispatch. Preparation additionally
    // expires queued work at its absolute deadline. The local engine is sequential.
    MathRenderService.queue = pending.then(() => {}, () => {});
    MathRenderService.inFlight.set(key, pending);
    const cleanup = (): void => {
      if (MathRenderService.inFlight.get(key) === pending) {
        MathRenderService.inFlight.delete(key);
      }
    };
    pending.then(cleanup, cleanup);
    return pending;
  }

  private static async perform(key: string, latex: string, display: boolean, fontSize: number,
    deadline: number): Promise<MathRenderResult> {
    const readinessTimeout: number = deadline > 0 ? Math.max(1, deadline - Date.now()) : 15000;
    if (!await MathRenderService.waitReady(readinessTimeout)) {
      return MathRenderService.failure();
    }
    const controller = MathRenderService.controller;
    if (!controller || (deadline > 0 && Date.now() >= deadline)) {
      return MathRenderService.failure();
    }
    const id: string = `${MathRenderService.generation}-${Date.now()}-${++MathRenderService.serial}`;
    return new Promise<MathRenderResult>((resolve) => {
      const timer = setTimeout(() => {
        MathRenderService.requests.delete(id);
        resolve(MathRenderService.failure());
      }, deadline > 0 ? Math.max(1, deadline - Date.now()) : 15000);
      MathRenderService.requests.set(id, { owner: MathRenderService.activeOwner, key, fontSize, resolve, timer });
      controller.runJavaScript(`window.renderMath(${JSON.stringify({ id, latex, display })}); true;`)
        .catch(() => {
          const request = MathRenderService.requests.get(id);
          if (request) {
            clearTimeout(timer);
            MathRenderService.requests.delete(id);
            resolve(MathRenderService.failure());
          }
        });
    });
  }

  static receive(value: string, owner: number): void {
    if (value.length > 300000) {
      return;
    }
    let pending: MathRequest | undefined;
    try {
      const packet = JSON.parse(value) as MathPacket;
      const request = MathRenderService.requests.get(packet.id);
      if (!request || request.owner !== owner || !MathRenderService.hosts.has(owner)) {
        return;
      }
      pending = request;
      clearTimeout(request.timer);
      MathRenderService.requests.delete(packet.id);
      if (packet.error || typeof packet.svg !== 'string' || packet.svg.length > 262144 ||
        !packet.svg.startsWith('<svg') || !Number.isFinite(packet.widthEm) || !Number.isFinite(packet.heightEm) ||
        packet.widthEm <= 0 || packet.heightEm <= 0 || packet.widthEm > 500 || packet.heightEm > 500 ||
        /<(script|image|foreignObject|a)(\s|>)/i.test(packet.svg) || /(?:href|onload|onerror)\s*=/i.test(packet.svg)) {
        request.resolve(MathRenderService.failure());
        return;
      }
      if (MathRenderService.generatedBytes + packet.svg.length * 3 > 32 * 1024 * 1024) {
        request.resolve(MathRenderService.failure());
        return;
      }
      const path: string = `${MathRenderService.directory}/${packet.id}.svg`;
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      MathRenderService.generatedFiles.add(path);
      let byteSize: number = 0;
      try {
        byteSize = fs.writeSync(file.fd, packet.svg);
        MathRenderService.generatedBytes += byteSize;
      } finally {
        fs.closeSync(file);
      }
      const result: MathRenderResult = {
        uri: `file://${path}`,
        width: packet.widthEm * request.fontSize,
        height: packet.heightEm * request.fontSize,
        error: false,
        byteSize
      };
      MathRenderService.cache.set(request.key, result);
      request.resolve(result);
    } catch (_) {
      // Formula content is private; errors must never include it in logs.
      pending?.resolve(MathRenderService.failure());
    }
  }

  private static waitReady(timeoutMs: number): Promise<boolean> {
    if (MathRenderService.ready) {
      return Promise.resolve(true);
    }
    return new Promise<boolean>((resolve) => {
      const item: MathWaiting = {
        resolve,
        timer: setTimeout(() => {
          MathRenderService.waiting = MathRenderService.waiting.filter((entry: MathWaiting) => entry !== item);
          resolve(false);
        }, timeoutMs)
      };
      MathRenderService.waiting.push(item);
    });
  }

  private static failure(): MathRenderResult {
    return { uri: '', width: 0, height: 0, error: true };
  }
}

export class MathRenderBridge {
  private owner: number;

  constructor(owner: number) {
    this.owner = owner;
  }

  receive(value: string): void {
    MathRenderService.receive(value, this.owner);
  }
}
