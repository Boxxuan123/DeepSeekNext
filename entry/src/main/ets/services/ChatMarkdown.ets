export type MarkdownInlineKind = 'text' | 'code' | 'math' | 'link' | 'citation';
export type MarkdownCitationKind = 'citation' | 'reference' | 'numeric';
export type MarkdownBlockKind = 'heading' | 'paragraph' | 'code' | 'quote' | 'listItem' | 'table' | 'divider' | 'math';
export type MarkdownTableAlignment = 'left' | 'center' | 'right';
export type MarkdownCheckState = 'none' | 'on' | 'off';

export interface MarkdownInline {
  kind: MarkdownInlineKind;
  text: string;
  bold: boolean;
  italic: boolean;
  strikethrough: boolean;
  href: string;
  citationId: string;
  citationKind: MarkdownCitationKind;
  display: boolean;
}

export interface MarkdownTableCell {
  text: string;
  inlines: MarkdownInline[];
}

export interface MarkdownTableRow {
  cells: MarkdownTableCell[];
  header: boolean;
}

export interface MarkdownBlock {
  id: string;
  kind: MarkdownBlockKind;
  text: string;
  inlines: MarkdownInline[];
  level: number;
  depth: number;
  ordered: boolean;
  order: number;
  checked: MarkdownCheckState;
  language: string;
  rows: MarkdownTableRow[];
  alignments: MarkdownTableAlignment[];
  display: boolean;
}

interface InlineStyle {
  bold: boolean;
  italic: boolean;
  strikethrough: boolean;
}

interface MarkdownLink {
  text: string;
  href: string;
  end: number;
}

interface DisplayMath {
  text: string;
  end: number;
  trailing: string;
}

/** Produces inert native UI tokens. It never interprets HTML or executes TeX. */
export class ChatMarkdown {
  static parse(content: string): MarkdownBlock[] {
    const lines: string[] = content.replace(/\r\n?/g, '\n').split('\n');
    const offsets: number[] = [];
    let offset: number = 0;
    lines.forEach((line: string) => {
      offsets.push(offset);
      offset += line.length + 1;
    });
    const result: MarkdownBlock[] = [];
    let index: number = 0;
    while (index < lines.length) {
      const line: string = lines[index];
      if (line.trim().length === 0) {
        index += 1;
        continue;
      }
      const block: MarkdownBlock = ChatMarkdown.block(`b-${offsets[index]}`);
      const fence: RegExpExecArray | null = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(line);
      if (fence) {
        block.kind = 'code';
        block.language = fence[2].trim().split(/\s+/)[0].replace(/[^a-zA-Z0-9_+#.-]/g, '').slice(0, 40);
        const marker: string = fence[1][0];
        const minimum: number = fence[1].length;
        const body: string[] = [];
        index += 1;
        while (index < lines.length) {
          const closing: string = lines[index].trim();
          if (closing.length >= minimum && closing.split(marker).join('').length === 0) {
            index += 1;
            break;
          }
          body.push(lines[index]);
          index += 1;
        }
        block.text = body.join('\n');
        result.push(block);
        continue;
      }
      const formula: DisplayMath | null = ChatMarkdown.displayMath(lines, index);
      if (formula) {
        block.kind = 'math';
        block.text = formula.text;
        block.display = true;
        result.push(block);
        if (formula.trailing.length > 0) {
          const trailing: MarkdownBlock = ChatMarkdown.block(`${block.id}-tail`);
          trailing.text = formula.trailing;
          trailing.inlines = ChatMarkdown.inline(trailing.text);
          result.push(trailing);
        }
        index = formula.end + 1;
        continue;
      }
      const heading: RegExpExecArray | null = /^ {0,3}(#{1,6})(?:\s+|$)(.*)$/.exec(line);
      if (heading) {
        block.kind = 'heading';
        block.level = heading[1].length;
        block.text = heading[2].replace(/\s+#+\s*$/, '').trim();
        block.inlines = ChatMarkdown.inline(block.text);
        result.push(block);
        index += 1;
        continue;
      }
      if (index + 1 < lines.length && /^ {0,3}(?:=+|-+)\s*$/.test(lines[index + 1]) &&
        !ChatMarkdown.startsBlock(line)) {
        block.kind = 'heading';
        block.level = lines[index + 1].trim()[0] === '=' ? 1 : 2;
        block.text = line.trim();
        block.inlines = ChatMarkdown.inline(block.text);
        result.push(block);
        index += 2;
        continue;
      }
      if (/^ {0,3}(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/.test(line)) {
        block.kind = 'divider';
        result.push(block);
        index += 1;
        continue;
      }
      if (index + 1 < lines.length && ChatMarkdown.isTableHeader(line, lines[index + 1])) {
        block.kind = 'table';
        const header: string[] = ChatMarkdown.tableCells(line);
        const alignments: string[] = ChatMarkdown.tableCells(lines[index + 1]);
        block.alignments = alignments.map((cell: string): MarkdownTableAlignment => {
          const trimmed: string = cell.trim();
          return trimmed.startsWith(':') && trimmed.endsWith(':') ? 'center' :
            trimmed.endsWith(':') ? 'right' : 'left';
        });
        block.rows.push(ChatMarkdown.tableRow(header, true));
        index += 2;
        while (index < lines.length && lines[index].trim().length > 0 && lines[index].includes('|') &&
          !ChatMarkdown.startsBlock(lines[index])) {
          block.rows.push(ChatMarkdown.tableRow(ChatMarkdown.tableCells(lines[index]), false));
          index += 1;
        }
        let columns: number = header.length;
        block.rows.forEach((row: MarkdownTableRow) => columns = Math.max(columns, row.cells.length));
        block.rows.forEach((row: MarkdownTableRow) => {
          while (row.cells.length < columns) {
            row.cells.push({ text: '', inlines: [] });
          }
        });
        while (block.alignments.length < columns) {
          block.alignments.push('left');
        }
        result.push(block);
        continue;
      }
      const quote: RegExpExecArray | null = /^ {0,3}((?:>\s*)+)(.*)$/.exec(line);
      if (quote) {
        block.kind = 'quote';
        block.depth = Math.max(1, quote[1].split('>').length - 1);
        const quoted: string[] = [];
        while (index < lines.length) {
          const match: RegExpExecArray | null = /^ {0,3}(?:>\s*)+(.*)$/.exec(lines[index]);
          if (!match) {
            break;
          }
          quoted.push(match[1]);
          index += 1;
        }
        block.text = quoted.join('\n');
        block.inlines = ChatMarkdown.inline(block.text);
        result.push(block);
        continue;
      }
      const list: RegExpExecArray | null = /^([ \t]*)(?:(\d+)[.)]|([-+*]))[ \t]+(.*)$/.exec(line);
      if (list) {
        block.kind = 'listItem';
        const indentation: number = list[1].replace(/\t/g, '    ').length;
        block.depth = Math.min(12, Math.floor(indentation / 2));
        block.ordered = list[2] !== undefined;
        block.order = block.ordered ? Math.min(Number(list[2]), 999999999) : 0;
        block.text = list[4];
        const task: RegExpExecArray | null = /^\[([ xX])\][ \t]+(.*)$/.exec(block.text);
        if (task) {
          block.checked = task[1] === ' ' ? 'off' : 'on';
          block.text = task[2];
        }
        index += 1;
        while (index < lines.length && lines[index].trim().length > 0 &&
          /^[ \t]+/.test(lines[index]) && !ChatMarkdown.startsBlock(lines[index]) &&
          lines[index].search(/\S/) > indentation) {
          block.text += '\n' + lines[index].trim();
          index += 1;
        }
        block.inlines = ChatMarkdown.inline(block.text);
        result.push(block);
        continue;
      }
      if (/^(?: {4}|\t)/.test(line)) {
        block.kind = 'code';
        const indented: string[] = [];
        while (index < lines.length && (/^(?: {4}|\t)/.test(lines[index]) || lines[index].length === 0)) {
          indented.push(lines[index].replace(/^(?: {4}|\t)/, ''));
          index += 1;
        }
        while (indented.length > 0 && indented[indented.length - 1] === '') {
          indented.pop();
        }
        block.text = indented.join('\n');
        result.push(block);
        continue;
      }
      const paragraph: string[] = [line];
      index += 1;
      while (index < lines.length && lines[index].trim().length > 0 &&
        !ChatMarkdown.startsBlock(lines[index]) &&
        !(index + 1 < lines.length && ChatMarkdown.isTableHeader(lines[index], lines[index + 1]))) {
        paragraph.push(lines[index]);
        index += 1;
      }
      block.text = paragraph.join('\n');
      block.inlines = ChatMarkdown.inline(block.text);
      result.push(block);
    }
    return result;
  }

  static inline(content: string): MarkdownInline[] {
    return ChatMarkdown.inlineWithStyle(content, { bold: false, italic: false, strikethrough: false }, 0);
  }

  private static inlineWithStyle(content: string, style: InlineStyle, depth: number): MarkdownInline[] {
    if (depth > 12) {
      return [ChatMarkdown.span('text', content, style)];
    }
    const result: MarkdownInline[] = [];
    let plain: string = '';
    let index: number = 0;
    const flush = (): void => {
      if (plain.length > 0) {
        result.push(ChatMarkdown.span('text', ChatMarkdown.entities(plain), style));
        plain = '';
      }
    };
    while (index < content.length) {
      const char: string = content[index];
      if (char === '\\' && /^\[(?:(?:citation|reference):)?\d+\]/.test(content.slice(index + 1))) {
        // The history adapter escapes unresolved references this way. They
        // remain literal text even if a later paragraph contains a TeX \\].
        plain += '[';
        index += 2;
        continue;
      }
      if (char === '`') {
        let count: number = 1;
        while (content[index + count] === '`') {
          count += 1;
        }
        const end: number = ChatMarkdown.codeEnd(content, index + count, count);
        if (end >= 0) {
          flush();
          let text: string = content.slice(index + count, end).replace(/\n/g, ' ');
          if (text.startsWith(' ') && text.endsWith(' ') && /\S/.test(text)) {
            text = text.slice(1, -1);
          }
          result.push(ChatMarkdown.span('code', text, style));
          index = end + count;
          continue;
        }
        plain += content.slice(index, index + count);
        index += count;
        continue;
      }
      const mathOpen: string = content.startsWith('\\(', index) ? '\\(' :
        content.startsWith('\\[', index) ? '\\[' : content.startsWith('$$', index) ? '$$' : char === '$' ? '$' : '';
      if (mathOpen.length > 0 && !ChatMarkdown.escaped(content, index)) {
        const mathClose: string = mathOpen === '\\(' ? '\\)' : mathOpen === '\\[' ? '\\]' : mathOpen;
        const end: number = ChatMarkdown.delimiterEnd(content, mathClose, index + mathOpen.length, false);
        const tex: string = end < 0 ? '' : content.slice(index + mathOpen.length, end);
        const valid: boolean = tex.length > 0 && (mathOpen !== '$' ||
          (!/^\s|\s$/.test(tex) && !tex.includes('\n')));
        if (valid) {
          flush();
          const span: MarkdownInline = ChatMarkdown.span('math', tex, style);
          span.display = mathOpen === '$$' || mathOpen === '\\[';
          result.push(span);
          index = end + mathClose.length;
          continue;
        }
        // An incomplete delimiter stays visible while a streamed formula grows.
        plain += mathOpen;
        index += mathOpen.length;
        continue;
      }
      if (char === '\\' && index + 1 < content.length && /[\\`*_{}\[\]()#+\-.!|>$~]/.test(content[index + 1])) {
        plain += content[index + 1];
        index += 2;
        continue;
      }
      if (char === '[') {
        const citation: RegExpExecArray | null = /^\[(citation|reference):(\d+)\]/.exec(content.slice(index));
        const numeric: RegExpExecArray | null = /^\[(\d+)\]/.exec(content.slice(index));
        if (citation || numeric) {
          const original: string = citation ? citation[0] : numeric ? numeric[0] : '';
          // [1](url) is a normal Markdown link; only a bare number is a candidate.
          if (content[index + original.length] !== '(') {
            flush();
            const span: MarkdownInline = ChatMarkdown.span('citation', original, style);
            span.citationId = citation ? citation[2] : numeric ? numeric[1] : '';
            span.citationKind = citation ? citation[1] === 'reference' ? 'reference' : 'citation' : 'numeric';
            result.push(span);
            index += original.length;
            continue;
          }
        }
      }
      if (char === '[' || (char === '!' && content[index + 1] === '[')) {
        const image: boolean = char === '!';
        const link: MarkdownLink | null = ChatMarkdown.link(content, index + (image ? 1 : 0));
        if (link) {
          flush();
          const labels: MarkdownInline[] = ChatMarkdown.inlineWithStyle(link.text, style, depth + 1);
          labels.forEach((span: MarkdownInline) => {
            span.kind = 'link';
            span.href = link.href;
            result.push(span);
          });
          if (image && labels.length > 0) {
            labels[0].text = '图片：' + labels[0].text;
          }
          index = link.end;
          continue;
        }
      }
      const marker: string = content.startsWith('***', index) ? '***' :
        content.startsWith('___', index) ? '___' : content.startsWith('**', index) ? '**' :
          content.startsWith('__', index) ? '__' : content.startsWith('~~', index) ? '~~' :
            char === '*' || char === '_' ? char : '';
      if (marker.length > 0 && !(char === '_' && index > 0 && /[\p{L}\p{N}]/u.test(content[index - 1]))) {
        const end: number = ChatMarkdown.delimiterEnd(content, marker, index + marker.length, true);
        if (end > index + marker.length && !/\s/.test(content[index + marker.length]) &&
          !/\s/.test(content[end - 1])) {
          flush();
          const nested: InlineStyle = {
            bold: style.bold || marker.length >= 2 && marker !== '~~',
            italic: style.italic || marker.length === 1 || marker.length === 3,
            strikethrough: style.strikethrough || marker === '~~'
          };
          result.push(...ChatMarkdown.inlineWithStyle(content.slice(index + marker.length, end), nested, depth + 1));
          index = end + marker.length;
          continue;
        }
      }
      const auto: RegExpExecArray | null = char === '<' ? /^<(https?:\/\/[^<>\s]+)>/.exec(content.slice(index)) : null;
      if (auto) {
        flush();
        const span: MarkdownInline = ChatMarkdown.span('link', auto[1], style);
        span.href = auto[1];
        result.push(span);
        index += auto[0].length;
        continue;
      }
      plain += char;
      index += 1;
    }
    if (plain.length > 0) {
      result.push(ChatMarkdown.span('text', ChatMarkdown.entities(plain), style));
    }
    return result;
  }

  private static block(id: string): MarkdownBlock {
    return {
      id, kind: 'paragraph', text: '', inlines: [], level: 0, depth: 0,
      ordered: false, order: 0, checked: 'none', language: '', rows: [], alignments: [], display: false
    };
  }

  private static span(kind: MarkdownInlineKind, text: string, style: InlineStyle): MarkdownInline {
    return {
      kind, text, bold: style.bold, italic: style.italic, strikethrough: style.strikethrough,
      href: '', citationId: '', citationKind: 'numeric', display: false
    };
  }

  private static escaped(content: string, position: number): boolean {
    let count: number = 0;
    for (let index: number = position - 1; index >= 0 && content[index] === '\\'; index -= 1) {
      count += 1;
    }
    return count % 2 === 1;
  }

  private static codeEnd(content: string, from: number, count: number): number {
    const marker: string = '`'.repeat(count);
    let position: number = content.indexOf(marker, from);
    while (position >= 0) {
      if (content[position - 1] !== '`' && content[position + count] !== '`') {
        return position;
      }
      position = content.indexOf(marker, position + count);
    }
    return -1;
  }

  private static delimiterEnd(content: string, marker: string, from: number, skipCode: boolean): number {
    let nestedEmphasis: boolean = false;
    for (let index: number = from; index < content.length; index += 1) {
      if (skipCode && content[index] === '`') {
        let length: number = 1;
        while (content[index + length] === '`') {
          length += 1;
        }
        const end: number = ChatMarkdown.codeEnd(content, index + length, length);
        if (end >= 0) {
          index = end + length - 1;
          continue;
        }
      }
      if (skipCode && (marker === '**' || marker === '__') && content[index] === marker.charAt(0) &&
        !ChatMarkdown.escaped(content, index)) {
        let count: number = 1;
        while (content[index + count] === marker.charAt(0)) {
          count += 1;
        }
        if (count === 1) {
          nestedEmphasis = !nestedEmphasis;
        } else {
          // In **bold *italic*** the first closing star belongs to italic.
          return index + (nestedEmphasis && count >= 3 ? 1 : 0);
        }
      }
      if (content.startsWith(marker, index) && !ChatMarkdown.escaped(content, index)) {
        return index;
      }
    }
    return -1;
  }

  private static link(content: string, from: number): MarkdownLink | null {
    let bracketDepth: number = 1;
    let index: number = from + 1;
    while (index < content.length && bracketDepth > 0) {
      if (!ChatMarkdown.escaped(content, index)) {
        if (content[index] === '[') {
          bracketDepth += 1;
        } else if (content[index] === ']') {
          bracketDepth -= 1;
        }
      }
      index += 1;
    }
    if (bracketDepth !== 0 || content[index] !== '(') {
      return null;
    }
    const label: string = content.slice(from + 1, index - 1);
    const start: number = index + 1;
    let parenthesisDepth: number = 1;
    let quote: string = '';
    index += 1;
    while (index < content.length && parenthesisDepth > 0) {
      const char: string = content[index];
      if (!ChatMarkdown.escaped(content, index)) {
        if ((char === '"' || char === "'") && (quote === char || quote === '' && /\s/.test(content[index - 1]))) {
          quote = quote === '' ? char : '';
        } else if (quote === '') {
          if (char === '(') {
            parenthesisDepth += 1;
          } else if (char === ')') {
            parenthesisDepth -= 1;
          }
        }
      }
      index += 1;
    }
    if (parenthesisDepth !== 0) {
      return null;
    }
    let destination: string = content.slice(start, index - 1).trim();
    if (destination.startsWith('<')) {
      const end: number = destination.indexOf('>');
      if (end < 0) {
        return null;
      }
      destination = destination.slice(1, end);
    } else {
      destination = destination.split(/\s+/)[0];
    }
    destination = ChatMarkdown.entities(destination.replace(/\\([()\\])/g, '$1'));
    if (!/^https?:\/\/[^\s<>]+$/i.test(destination)) {
      return null;
    }
    return { text: label, href: destination, end: index };
  }

  private static displayMath(lines: string[], from: number): DisplayMath | null {
    const opening: RegExpExecArray | null = /^ {0,3}(\$\$|\\\[)(.*)$/.exec(lines[from]);
    if (!opening) {
      return null;
    }
    const close: string = opening[1] === '$$' ? '$$' : '\\]';
    const chunks: string[] = [];
    for (let index: number = from; index < lines.length; index += 1) {
      const line: string = index === from ? opening[2] : lines[index];
      const position: number = ChatMarkdown.delimiterEnd(line, close, 0, false);
      if (position >= 0) {
        chunks.push(line.slice(0, position));
        return { text: chunks.join('\n').trim(), end: index, trailing: line.slice(position + close.length).trim() };
      }
      chunks.push(line);
    }
    return null;
  }

  private static startsBlock(line: string): boolean {
    return /^ {0,3}(?:#{1,6}(?:\s|$)|`{3,}|~{3,}|>|\$\$|\\\[)/.test(line) ||
      /^[ \t]*(?:\d+[.)]|[-+*])[ \t]+/.test(line) ||
      /^ {0,3}(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/.test(line);
  }

  private static isTableHeader(first: string, second: string): boolean {
    if (!first.includes('|') || !second.includes('|')) {
      return false;
    }
    const header: string[] = ChatMarkdown.tableCells(first);
    const separators: string[] = ChatMarkdown.tableCells(second);
    return header.length === separators.length && separators.length > 0 &&
      separators.every((cell: string) => /^:?-{3,}:?$/.test(cell.trim()));
  }

  private static tableCells(line: string): string[] {
    let source: string = line.trim();
    if (source.startsWith('|')) {
      source = source.slice(1);
    }
    if (source.endsWith('|') && !ChatMarkdown.escaped(source, source.length - 1)) {
      source = source.slice(0, -1);
    }
    const cells: string[] = [];
    let text: string = '';
    let code: number = 0;
    let index: number = 0;
    while (index < source.length) {
      if (code === 0 && !ChatMarkdown.escaped(source, index)) {
        const open: string = source.startsWith('\\(', index) ? '\\(' :
          source.startsWith('\\[', index) ? '\\[' : source.startsWith('$$', index) ? '$$' :
            source[index] === '$' ? '$' : '';
        if (open.length > 0) {
          const close: string = open === '\\(' ? '\\)' : open === '\\[' ? '\\]' : open;
          const end: number = ChatMarkdown.delimiterEnd(source, close, index + open.length, false);
          if (end >= 0) {
            text += source.slice(index, end + close.length);
            index = end + close.length;
            continue;
          }
        }
      }
      if (source[index] === '`' && !ChatMarkdown.escaped(source, index)) {
        let count: number = 1;
        while (source[index + count] === '`') {
          count += 1;
        }
        if (code === 0) {
          code = count;
        } else if (code === count) {
          code = 0;
        }
        text += source.slice(index, index + count);
        index += count;
        continue;
      }
      if (source[index] === '|' && code === 0 && !ChatMarkdown.escaped(source, index)) {
        cells.push(text.trim());
        text = '';
      } else {
        text += source[index];
      }
      index += 1;
    }
    cells.push(text.trim());
    return cells;
  }

  private static tableRow(cells: string[], header: boolean): MarkdownTableRow {
    return { header, cells: cells.map((text: string): MarkdownTableCell => ({ text, inlines: ChatMarkdown.inline(text) })) };
  }

  private static entities(text: string): string {
    return text.replace(/&(?:amp|lt|gt|quot|apos|#39);/g, (entity: string): string => {
      switch (entity) {
        case '&amp;': return '&';
        case '&lt;': return '<';
        case '&gt;': return '>';
        case '&quot;': return '"';
        default: return "'";
      }
    });
  }
}
