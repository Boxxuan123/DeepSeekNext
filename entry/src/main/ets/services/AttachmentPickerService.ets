import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { util } from '@kit.ArkTS';

export type AttachmentPickerKind = '照片' | '图片' | '文件';

export interface PickedAttachment {
  uri: string;
  name: string;
  mimeType: string;
  size: number;
}

/** User-selected URIs only; system pickers do not require camera or media permissions. */
export class AttachmentPickerService {
  static readonly MAX_ATTACHMENTS: number = 9;
  // The first-party web client uses 0x6400000 bytes as its default file limit.
  // Server-provided model limits may be lower; read() accepts a lower limit.
  static readonly MAX_FILE_BYTES: number = 100 * 1024 * 1024;
  private static readonly READ_CHUNK_BYTES: number = 256 * 1024;
  private static readonly cachedFiles: Map<string, string> = new Map();

  static async pick(context: common.UIAbilityContext, kind: AttachmentPickerKind,
    maxSelectNumber: number = AttachmentPickerService.MAX_ATTACHMENTS): Promise<PickedAttachment[]> {
    if (!Number.isFinite(maxSelectNumber)) {
      throw new Error('attachment-invalid-count');
    }
    const count: number = Math.min(AttachmentPickerService.MAX_ATTACHMENTS,
      Math.max(0, Math.floor(maxSelectNumber)));
    if (count === 0) {
      return [];
    }
    let uris: string[] = [];
    try {
      if (kind === '照片') {
        const result: cameraPicker.PickerResult = await cameraPicker.pick(context,
          [cameraPicker.PickerMediaType.PHOTO], {
            cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
          });
        if (result.resultCode !== 0 || !result.resultUri) {
          return [];
        }
        uris = [result.resultUri];
      } else if (kind === '图片') {
        const result: photoAccessHelper.PhotoSelectResult = await new photoAccessHelper.PhotoViewPicker().select({
          MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
          maxSelectNumber: count
        });
        uris = result.photoUris ?? [];
      } else if (kind === '文件') {
        uris = await new picker.DocumentViewPicker(context).select({
          maxSelectNumber: count,
          selectMode: picker.DocumentSelectMode.FILE
        });
      } else {
        throw new Error('attachment-invalid-picker');
      }
    } catch (error) {
      if (AttachmentPickerService.isCancellation(error as BusinessError)) {
        return [];
      }
      throw error as Error;
    }
    const selected: PickedAttachment[] = [];
    const seen: Set<string> = new Set();
    try {
      // Cache while the picker grant is valid. Upload/retry/preview only use
      // the sandbox copy, including after the application goes to background.
      for (const uri of uris) {
        if (selected.length >= count) {
          break;
        }
        if (uri && !seen.has(uri)) {
          seen.add(uri);
          const attachment: PickedAttachment = await AttachmentPickerService.describe(uri);
          selected.push(await AttachmentPickerService.cacheAttachment(context, attachment));
        }
      }
      return selected;
    } catch (error) {
      for (const item of selected) {
        try {
          await AttachmentPickerService.release(item.uri);
        } catch (_) {
          // Keep the original selection error if cleanup also fails.
        }
      }
      throw error as Error;
    }
  }

  /** Only URIs minted by this service can remove a file in its private cache. */
  static async release(uri: string): Promise<void> {
    const path: string | undefined = AttachmentPickerService.cachedFiles.get(uri);
    if (!path) {
      return;
    }
    try {
      await fs.unlink(path);
      AttachmentPickerService.cachedFiles.delete(uri);
    } catch (error) {
      if ((error as BusinessError).code === 13900002) {
        AttachmentPickerService.cachedFiles.delete(uri);
        return;
      }
      throw error as Error;
    }
  }

  private static async cacheAttachment(context: common.UIAbilityContext,
    attachment: PickedAttachment): Promise<PickedAttachment> {
    const directory: string = `${context.cacheDir}/deepseek_attachments`;
    let target: string = '';
    let file: fs.File | undefined;
    try {
      try {
        await fs.mkdir(directory, true);
      } catch (error) {
        if ((error as BusinessError).code !== 13900015) {
          throw error as Error;
        }
      }
      const directoryStat: fs.Stat = await fs.stat(directory);
      if (!directoryStat.isDirectory()) {
        throw new Error('attachment-cache-unavailable');
      }
      const suffix: string = /\.[a-z0-9]{1,12}$/i.exec(attachment.name)?.[0] ?? '';
      target = `${directory}/${util.generateRandomUUID()}${suffix}`;
      file = await fs.open(attachment.uri, fs.OpenMode.READ_ONLY);
      const before: fs.Stat = await fs.stat(file.fd);
      AttachmentPickerService.validateSize(before, AttachmentPickerService.MAX_FILE_BYTES);
      if (before.size !== attachment.size) {
        throw new Error('attachment-changed');
      }
      await fs.copyFile(file.fd, target);
      const after: fs.Stat = await fs.stat(target);
      const sourceAfter: fs.Stat = await fs.stat(file.fd);
      AttachmentPickerService.validateSize(after, AttachmentPickerService.MAX_FILE_BYTES);
      AttachmentPickerService.validateSize(sourceAfter, AttachmentPickerService.MAX_FILE_BYTES);
      if (after.size !== before.size || sourceAfter.size !== before.size) {
        throw new Error('attachment-changed');
      }
      await AttachmentPickerService.closeFile(file);
      file = undefined;
      const uri: string = fileUri.getUriFromPath(target);
      AttachmentPickerService.cachedFiles.set(uri, target);
      return { uri, name: attachment.name, mimeType: attachment.mimeType, size: attachment.size };
    } catch (error) {
      if (target) {
        try {
          await fs.unlink(target);
        } catch (_) {
          // copyFile may fail before creating its destination.
        }
      }
      throw error as Error;
    } finally {
      if (file) {
        await AttachmentPickerService.closeFile(file);
      }
    }
  }

  /** Read at most 100 MiB asynchronously, including short reads and a size-change check. */
  static async read(uri: string,
    maxBytes: number = AttachmentPickerService.MAX_FILE_BYTES): Promise<ArrayBuffer> {
    AttachmentPickerService.validateUri(uri);
    if (!Number.isSafeInteger(maxBytes) || maxBytes <= 0) {
      throw new Error('attachment-invalid-limit');
    }
    const limit: number = Math.min(maxBytes, AttachmentPickerService.MAX_FILE_BYTES);
    let file: fs.File | undefined;
    try {
      file = await fs.open(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = await fs.stat(file.fd);
      AttachmentPickerService.validateSize(stat, limit);
      const output: ArrayBuffer = new ArrayBuffer(stat.size);
      const view: Uint8Array = new Uint8Array(output);
      let offset: number = 0;
      while (offset < stat.size) {
        const chunk: ArrayBuffer = new ArrayBuffer(Math.min(
          AttachmentPickerService.READ_CHUNK_BYTES, stat.size - offset));
        const length: number = await fs.read(file.fd, chunk, { length: chunk.byteLength });
        if (length <= 0 || length > chunk.byteLength) {
          throw new Error('attachment-changed');
        }
        view.set(new Uint8Array(chunk, 0, length), offset);
        offset += length;
      }
      // A provider can replace or grow a selected file after its initial stat.
      if (await fs.read(file.fd, new ArrayBuffer(1), { length: 1 }) !== 0) {
        throw new Error('attachment-changed');
      }
      return output;
    } catch (error) {
      throw error as Error;
    } finally {
      if (file) {
        await AttachmentPickerService.closeFile(file);
      }
    }
  }

  private static async describe(uri: string): Promise<PickedAttachment> {
    AttachmentPickerService.validateUri(uri);
    let file: fs.File | undefined;
    try {
      file = await fs.open(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = await fs.stat(file.fd);
      AttachmentPickerService.validateSize(stat, AttachmentPickerService.MAX_FILE_BYTES);
      const name: string = AttachmentPickerService.fileName(uri);
      const header: ArrayBuffer = new ArrayBuffer(Math.min(512, stat.size));
      const headerView: Uint8Array = new Uint8Array(header);
      let headerLength: number = 0;
      while (headerLength < header.byteLength) {
        const part: ArrayBuffer = new ArrayBuffer(header.byteLength - headerLength);
        const length: number = await fs.read(file.fd, part, { length: part.byteLength });
        if (length <= 0) {
          break;
        }
        if (length > part.byteLength) {
          throw new Error('attachment-invalid-file');
        }
        headerView.set(new Uint8Array(part, 0, length), headerLength);
        headerLength += length;
      }
      const bytes: Uint8Array = new Uint8Array(header, 0, Math.max(0, headerLength));
      const extensionMime: string = AttachmentPickerService.extensionMime(name);
      return {
        uri,
        name,
        mimeType: AttachmentPickerService.contentMime(bytes) || extensionMime,
        size: stat.size
      };
    } catch (error) {
      throw error as Error;
    } finally {
      if (file) {
        await AttachmentPickerService.closeFile(file);
      }
    }
  }

  private static validateUri(uri: string): void {
    if (typeof uri !== 'string' || !uri.startsWith('file://') || uri.length > 8192 || /[\r\n\0]/.test(uri)) {
      throw new Error('attachment-invalid-uri');
    }
  }

  private static validateSize(stat: fs.Stat, limit: number): void {
    try {
      if (stat.isDirectory() || !Number.isSafeInteger(stat.size) || stat.size < 0) {
        throw new Error('attachment-invalid-file');
      }
      if (stat.size > limit) {
        throw new Error('attachment-too-large');
      }
    } catch (error) {
      throw error as Error;
    }
  }

  private static async closeFile(file: fs.File): Promise<void> {
    try {
      await fs.close(file);
    } catch (error) {
      throw error as Error;
    }
  }

  private static fileName(uri: string): string {
    // FileUri understands document/media URIs and percent-encoded names. Do not
    // decode its result again: a literal "%20" may be part of the real name.
    try {
      const name: string = new fileUri.FileUri(uri).name.replace(/[\\/\u0000-\u001f\u007f]/g, '_');
      if (!name || name === '.' || name === '..') {
        throw new Error('attachment-missing-name');
      }
      return name;
    } catch (error) {
      throw error as Error;
    }
  }

  private static extensionMime(name: string): string {
    const dot: number = name.lastIndexOf('.');
    const extension: string = dot >= 0 ? name.slice(dot).toLowerCase() : '';
    if (extension) {
      try {
        const typeId: string = uniformTypeDescriptor.getUniformDataTypeByFilenameExtension(extension);
        const types: string[] = uniformTypeDescriptor.getTypeDescriptor(typeId).mimeTypes;
        for (const mime of types) {
          if (/^[a-z0-9!#$&^_.+-]+\/[a-z0-9!#$&^_.+-]+$/i.test(mime)) {
            return mime.toLowerCase();
          }
        }
      } catch (_) {
        // Unknown extensions can have a generated UTD with no MIME mapping.
      }
    }
    const fallback: Record<string, string> = {
      '.txt': 'text/plain', '.md': 'text/markdown', '.csv': 'text/csv', '.json': 'application/json',
      '.pdf': 'application/pdf', '.doc': 'application/msword',
      '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xls': 'application/vnd.ms-excel',
      '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.ppt': 'application/vnd.ms-powerpoint',
      '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.gif': 'image/gif',
      '.webp': 'image/webp', '.heic': 'image/heic', '.heif': 'image/heif', '.avif': 'image/avif',
      '.bmp': 'image/bmp', '.tif': 'image/tiff', '.tiff': 'image/tiff', '.svg': 'image/svg+xml'
    };
    return fallback[extension] ?? 'application/octet-stream';
  }

  private static contentMime(bytes: Uint8Array): string {
    if (AttachmentPickerService.startsWith(bytes, [0xFF, 0xD8, 0xFF])) {
      return 'image/jpeg';
    }
    if (AttachmentPickerService.startsWith(bytes, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return 'image/png';
    }
    if (AttachmentPickerService.ascii(bytes, 0, 6) === 'GIF87a' ||
      AttachmentPickerService.ascii(bytes, 0, 6) === 'GIF89a') {
      return 'image/gif';
    }
    if (AttachmentPickerService.ascii(bytes, 0, 4) === 'RIFF' &&
      AttachmentPickerService.ascii(bytes, 8, 4) === 'WEBP') {
      return 'image/webp';
    }
    if (AttachmentPickerService.ascii(bytes, 0, 5) === '%PDF-') {
      return 'application/pdf';
    }
    if (AttachmentPickerService.startsWith(bytes, [0x49, 0x49, 0x2A, 0x00]) ||
      AttachmentPickerService.startsWith(bytes, [0x4D, 0x4D, 0x00, 0x2A])) {
      return 'image/tiff';
    }
    if (AttachmentPickerService.ascii(bytes, 0, 2) === 'BM') {
      return 'image/bmp';
    }
    if (AttachmentPickerService.ascii(bytes, 4, 4) === 'ftyp') {
      const brand: string = AttachmentPickerService.ascii(bytes, 8, 4);
      if (brand === 'avif' || brand === 'avis') {
        return 'image/avif';
      }
      if (['heic', 'heix', 'hevc', 'hevx'].includes(brand)) {
        return 'image/heic';
      }
      if (brand === 'mif1' || brand === 'msf1') {
        return 'image/heif';
      }
    }
    return '';
  }

  private static startsWith(bytes: Uint8Array, prefix: number[]): boolean {
    return bytes.length >= prefix.length && prefix.every((value: number, index: number) => bytes[index] === value);
  }

  private static ascii(bytes: Uint8Array, offset: number, length: number): string {
    if (bytes.length < offset + length) {
      return '';
    }
    let value: string = '';
    for (let index: number = offset; index < offset + length; index++) {
      value += String.fromCharCode(bytes[index]);
    }
    return value;
  }

  private static isCancellation(error: BusinessError): boolean {
    // Normal dismissal returns empty URI arrays (camera resultCode -1). Some
    // picker implementations reject with an explicit cancellation message.
    return error?.code === 0 || /\b(cancelled|canceled|cancel)\b|用户取消|已取消/i.test(error?.message ?? '');
  }
}
