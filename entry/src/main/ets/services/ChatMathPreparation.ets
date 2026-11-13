import { ChatMessage } from '../models/ChatMessage';
import { ChatMarkdown, MarkdownBlock, MarkdownInline, MarkdownTableCell, MarkdownTableRow } from './ChatMarkdown';
import { MathRenderResult, MathRenderService } from './MathRenderService';

export interface ChatMathFormula {
  key: string;
  latex: string;
  display: boolean;
  fontSize: number;
}

/** Shares the renderer's ready cache with historical and incrementally growing native Markdown. */
export class ChatMathPreparation {
  static key(latex: string, display: boolean, fontSize: number): string {
    return `${fontSize}:${display}:${latex}`;
  }

  static collect(blocks: MarkdownBlock[], fontSize: number): ChatMathFormula[] {
    const work: Map<string, ChatMathFormula> = new Map();
    const add = (latex: string, display: boolean): void => {
      const key: string = ChatMathPreparation.key(latex, display, fontSize);
      if (latex.length > 0 && latex.length <= 6000 && !work.has(key)) {
        work.set(key, { key, latex, display, fontSize });
      }
    };
    const inline = (items: MarkdownInline[]): void => {
      items.forEach((item: MarkdownInline) => {
        if (item.kind === 'math') {
          // MarkdownContent places all inline tokens in native ImageSpans.
          add(item.text, false);
        }
      });
    };
    blocks.forEach((block: MarkdownBlock) => {
      if (block.kind === 'math') {
        add(block.text, true);
      }
      inline(block.inlines);
      block.rows.forEach((row: MarkdownTableRow) => {
        row.cells.forEach((cell: MarkdownTableCell) => inline(cell.inlines));
      });
    });
    return Array.from(work.values());
  }

  static cached(work: ChatMathFormula[]): Map<string, MathRenderResult> {
    const ready: Map<string, MathRenderResult> = new Map();
    work.forEach((item: ChatMathFormula) => {
      const result = MathRenderService.getCached(item.latex, item.display, item.fontSize);
      if (result && !result.error && result.uri.length > 0) {
        ready.set(item.key, result);
      }
    });
    return ready;
  }

  /** Returns one snapshot, including partial successes, within the caller's budget. */
  static async prepare(work: ChatMathFormula[], timeoutMs: number = 1800): Promise<Map<string, MathRenderResult>> {
    const ready: Map<string, MathRenderResult> = ChatMathPreparation.cached(work);
    const budget: number = Number.isFinite(timeoutMs) ? Math.max(0, Math.min(timeoutMs, 5000)) : 1800;
    const pending: ChatMathFormula[] = work.filter((item: ChatMathFormula) => !ready.has(item.key));
    if (pending.length === 0 || budget === 0) {
      return ready;
    }
    const deadline: number = Date.now() + budget;
    let stopped: boolean = false;
    let timer: number = -1;
    const timeout: Promise<void> = new Promise<void>((resolve) => {
      timer = setTimeout(() => {
        stopped = true;
        resolve();
      }, budget);
    });
    const render: Promise<void> = (async (): Promise<void> => {
      // Do not enqueue an entire history behind a slow or unavailable host.
      for (let index: number = 0; index < pending.length; index += 1) {
        if (stopped || Date.now() >= deadline) {
          break;
        }
        const item: ChatMathFormula = pending[index];
        try {
          const result = await MathRenderService.renderBefore(item.latex, item.display, item.fontSize, deadline);
          if (stopped) {
            break;
          }
          if (!result.error && result.uri.length > 0) {
            ready.set(item.key, result);
          }
        } catch (_) {
          // Keep malformed or unavailable formulas as readable source text.
        }
      }
    })();
    await Promise.race([render, timeout]);
    stopped = true;
    clearTimeout(timer);
    // A late host reply may fill its cache, but cannot mutate this returned snapshot.
    return new Map(ready);
  }

  /** The conversation opens at its tail; older rows prepare on demand as they appear. */
  static async prepareHistory(messages: ChatMessage[], timeoutMs: number = 1800): Promise<void> {
    const selected: ChatMessage[] = messages.slice(-4).filter((message: ChatMessage) => message.role === 'assistant');
    const work: Map<string, ChatMathFormula> = new Map();
    const add = (content: string, fontSize: number): void => {
      if (work.size >= 64 || content.length === 0) {
        return;
      }
      const formulas: ChatMathFormula[] = ChatMathPreparation.collect(ChatMarkdown.parse(content), fontSize);
      for (let index: number = formulas.length - 1; index >= 0 && work.size < 64; index -= 1) {
        const item: ChatMathFormula = formulas[index];
        work.set(item.key, item);
      }
    };
    // Visible answer bodies precede collapsed reasoning panels; newest formulas go first.
    for (let index: number = selected.length - 1; index >= 0; index -= 1) {
      add(selected[index].content, 16);
    }
    for (let index: number = selected.length - 1; index >= 0; index -= 1) {
      add(selected[index].reasoning.replace(/^\s*[-*+]\s+/, ''), 14);
    }
    await ChatMathPreparation.prepare(Array.from(work.values()), timeoutMs);
  }
}
