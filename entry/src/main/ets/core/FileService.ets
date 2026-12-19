import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker, fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { StorageService } from './StorageService';

class LumiFileFlowReference { finalPath: string = ''; }
class LumiBackupDeliveryRef { path: string = ''; exportedAt: number = 0; }
export class LumiOrganizeFailure { name: string = ''; reason: string = ''; }
export class LumiOrganizeResult { succeeded: string[] = []; failed: LumiOrganizeFailure[] = []; }

export interface TextFileResult { name: string; content: string; }
export interface WorkspaceFile {
  id: string;
  name: string;
  path: string;
  size: number;
  mime: string;
  createdAt: number;
  trashedAt?: number;
  collectionId?: string;
  sourcePaths?: string[];
  role?: string;
  tags?: string[];
  pageCount?: number;
}

/** All imported documents become private copies. Picker URIs are never persisted. */
export class FileService {
  static readonly MAX_TEXT_BYTES: number = 4 * 1024 * 1024;
  static readonly MAX_FILE_BYTES: number = 100 * 1024 * 1024;
  private static counter: number = 0;
  private static catalogWrites: Promise<void> = Promise.resolve();

  static directory(ctx: common.UIAbilityContext): string {
    const path = ctx.filesDir + '/workspace';
    if (!fs.accessSync(path)) { fs.mkdirSync(path, true); }
    return path;
  }

  private static utf8Length(text: string): number {
    let bytes = 0;
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i);
      if (code < 0x80) { bytes += 1; }
      else if (code < 0x800) { bytes += 2; }
      else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
        const next = text.charCodeAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) { bytes += 4; i++; }
        else { bytes += 3; }
      } else { bytes += 3; }
    }
    return bytes;
  }

  private static truncateUtf8(text: string, maxChars: number, maxBytes: number): string {
    let result = '';
    let bytes = 0;
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i);
      let stepChars = 1;
      let stepBytes = 1;
      if (code < 0x80) { stepBytes = 1; }
      else if (code < 0x800) { stepBytes = 2; }
      else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
        const next = text.charCodeAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) { stepChars = 2; stepBytes = 4; }
        else { stepBytes = 3; }
      } else { stepBytes = 3; }
      if (result.length + stepChars > maxChars || bytes + stepBytes > maxBytes) { break; }
      result += stepChars === 2 ? text.slice(i, i + 2) : text.charAt(i);
      bytes += stepBytes;
      if (stepChars === 2) { i++; }
    }
    return result;
  }

  static cleanName(name: string): string {
    const cleaned = (name || '').replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_');
    if (!cleaned || cleaned === '.' || cleaned === '..') { return 'document'; }
    const dot = cleaned.lastIndexOf('.');
    const ext = dot > 0 && cleaned.length - dot <= 20 && /^\.[A-Za-z0-9]+$/.test(cleaned.substring(dot))
      ? cleaned.substring(dot) : '';
    if (!ext) {
      const trimmed = FileService.truncateUtf8(cleaned, 120, 180);
      return !trimmed || trimmed === '.' || trimmed === '..' ? 'document' : trimmed;
    }
    const stem = cleaned.substring(0, dot);
    const maxStemChars = Math.max(1, 120 - ext.length);
    const maxStemBytes = Math.max(4, 180 - FileService.utf8Length(ext));
    const keptStem = FileService.truncateUtf8(stem, maxStemChars, maxStemBytes);
    return (keptStem && keptStem !== '.' && keptStem !== '..' ? keptStem : 'document') + ext;
  }

  static outputPath(ctx: common.UIAbilityContext, name: string): string {
    FileService.counter++;
    return FileService.directory(ctx) + '/' + Date.now().toString() + '_' + FileService.counter.toString() + '_' + FileService.cleanName(name);
  }

  static isOwnedPath(ctx: common.UIAbilityContext, path: string): boolean {
    const prefix = ctx.filesDir + '/workspace/';
    if (typeof path !== 'string' || !path.startsWith(prefix)) { return false; }
    const name = path.substring(prefix.length);
    return name.length > 0 && name !== '.' && name !== '..' && !name.includes('/') && !name.includes('\\') && !name.includes('\u0000');
  }

  static isTempBackupPath(ctx: common.UIAbilityContext, path: string): boolean {
    if (!ctx.cacheDir || typeof path !== 'string') { return false; }
    const prefix = ctx.cacheDir + '/lumi_restore_';
    if (!path.startsWith(prefix)) { return false; }
    const tail = path.substring(ctx.cacheDir.length + 1);
    return tail.length > 0 && tail !== '.' && tail !== '..' && !tail.includes('/') && !tail.includes('\\') && !tail.includes('\u0000');
  }

  static assertOwned(ctx: common.UIAbilityContext, path: string): void {
    if (!FileService.isOwnedPath(ctx, path) || !fs.accessSync(path)) { throw new Error('工作区文件不存在，请重新导入原文件'); }
    const stat = fs.lstatSync(path);
    if (!stat.isFile() || stat.isSymbolicLink()) { throw new Error('工作区文件路径无效，请重新导入'); }
  }

  static assertOwnedOrTempBackup(ctx: common.UIAbilityContext, path: string): void {
    if ((!FileService.isOwnedPath(ctx, path) && !FileService.isTempBackupPath(ctx, path)) || !fs.accessSync(path)) {
      throw new Error('工作区文件不存在，请重新导入原文件');
    }
    const stat = fs.lstatSync(path);
    if (!stat.isFile() || stat.isSymbolicLink()) { throw new Error('工作区文件路径无效，请重新导入'); }
  }

  /** Supply the full catalog under the write lock. Calling list() here would wait for this same write. */
  static async withCatalogLock<T>(ctx: common.UIAbilityContext,
    operation: (catalog: WorkspaceFile[]) => Promise<T>): Promise<T> {
    const next: Promise<T> = FileService.catalogWrites.then(async (): Promise<T> => {
      const catalog = await FileService.readCatalog(ctx, true);
      return operation(catalog);
    });
    FileService.catalogWrites = next.then((): void => {}, (): void => {});
    return await next;
  }

  private static async readCatalog(ctx: common.UIAbilityContext, includeTrash: boolean = false): Promise<WorkspaceFile[]> {
    const data = await StorageService.getValue('workspace', '[]');
    const list = JSON.parse(data) as WorkspaceFile[];
    if (!Array.isArray(list)) { throw new Error('工作区索引无效'); }
    const seen = new Set<string>();
    const results: WorkspaceFile[] = [];
    for (const file of list) {
      if (file === null || typeof file !== 'object' || typeof file.name !== 'string' || typeof file.id !== 'string' ||
        !FileService.isOwnedPath(ctx, file.path) || seen.has(file.path)) { continue; }
      if (!includeTrash && file.trashedAt) { continue; }
      try {
        FileService.assertOwned(ctx, file.path);
        const stat = fs.lstatSync(file.path);
        seen.add(file.path);
        results.push({
          id: file.path.substring(file.path.lastIndexOf('/') + 1),
          name: FileService.cleanName(file.name),
          path: file.path,
          size: stat.size,
          mime: FileService.mime(file.name),
          createdAt: typeof file.createdAt === 'number' ? file.createdAt : 0,
          trashedAt: file.trashedAt || 0,
          collectionId: file.collectionId || '',
          sourcePaths: file.sourcePaths || [],
          role: file.role || '',
          tags: file.tags || [],
          pageCount: file.pageCount || 0
        } as WorkspaceFile);
      } catch (_) {}
    }
    return results;
  }

  static async list(ctx: common.UIAbilityContext, includeTrash: boolean = false): Promise<WorkspaceFile[]> {
    await FileService.catalogWrites;
    return FileService.readCatalog(ctx, includeTrash);
  }

  static async register(ctx: common.UIAbilityContext, path: string, name: string): Promise<WorkspaceFile> {
    FileService.assertOwned(ctx, path);
    const file: WorkspaceFile = {
      id: path.substring(path.lastIndexOf('/') + 1), name: FileService.cleanName(name), path: path,
      size: fs.statSync(path).size, mime: FileService.mime(name), createdAt: Date.now()
    };
    const write = FileService.catalogWrites.then(async () => {
      const list = (await FileService.readCatalog(ctx, true)).filter((entry: WorkspaceFile) => entry.path !== path);
      list.unshift(file);
      await StorageService.setValue('workspace', JSON.stringify(list));
    });
    FileService.catalogWrites = write.catch(() => {});
    await write;
    return file;
  }

  static async readText(ctx: common.UIAbilityContext, path: string): Promise<string> {
    FileService.assertOwnedOrTempBackup(ctx, path);
    if ((await fs.stat(path)).size > FileService.MAX_TEXT_BYTES) { throw new Error('文本导入上限为 4 MB，请拆分后再处理'); }
    return (await fs.readText(path)).replace(/^\uFEFF/, '');
  }

  static async pickFiles(ctx: common.UIAbilityContext, filters: string[] = [], max: number = 20,
    maxBytes: number = FileService.MAX_FILE_BYTES): Promise<WorkspaceFile[]> {
    const view = new picker.DocumentViewPicker(ctx);
    const uris = await view.select({ fileSuffixFilters: filters, maxSelectNumber: max });
    return FileService.importUris(ctx, uris, maxBytes);
  }

  static async importUris(ctx: common.UIAbilityContext, uris: string[], maxBytes: number = FileService.MAX_FILE_BYTES): Promise<WorkspaceFile[]> {
    if (uris.length > 20) { throw new Error('一次最多导入 20 个文件'); }
    const results: WorkspaceFile[] = [];
    for (let i = 0; i < uris.length; i++) {
      const uri = uris[i];
      const baseUri = uri.split('?')[0];
      const rawSegment = baseUri.substring(baseUri.lastIndexOf('/') + 1);
      let decodedName = rawSegment;
      try { decodedName = decodeURIComponent(rawSegment); } catch (_) {}
      const name = FileService.cleanName(decodedName);
      const source = await fs.open(uri, fs.OpenMode.READ_ONLY);
      const path = FileService.outputPath(ctx, name);
      try {
        const stat = await fs.stat(source.fd);
        if (!stat.isFile() || stat.size > maxBytes) { throw new Error('文件超过导入大小上限'); }
        await fs.copyFile(source.fd, path);
        await fs.close(source);
        results.push(await FileService.register(ctx, path, name));
      } catch (error) {
        try { await fs.close(source); } catch (_) {}
        try { if (fs.accessSync(path)) { await fs.unlink(path); } } catch (_) {}
        throw new Error((error as Error).message || '导入文件失败，请重试');
      }
    }
    return results;
  }

  static async pickText(ctx: common.UIAbilityContext, filters: string[] = ['文本与数据|.txt,.md,.csv,.json,.xml']): Promise<TextFileResult> {
    const files = await FileService.pickFiles(ctx, filters, 1, FileService.MAX_TEXT_BYTES);
    if (files.length === 0) { throw new Error('已取消选择文件'); }
    const file = files[0];
    if (file.size > FileService.MAX_TEXT_BYTES) { throw new Error('文本导入上限为 4 MB，请拆分后再处理'); }
    const content = await FileService.readText(ctx, file.path);
    return { name: file.name, content: content.replace(/^\uFEFF/, '') };
  }

  static async writeText(ctx: common.UIAbilityContext, name: string, content: string): Promise<string> {
    const path = FileService.outputPath(ctx, name);
    const file = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    let closed = false;
    try {
      const written = await fs.write(file.fd, content);
      if (written <= 0 && content.length > 0) { throw new Error('写入文件失败'); }
      await fs.close(file);
      closed = true;
      await FileService.register(ctx, path, name);
      return path;
    } catch (error) {
      if (!closed) { try { await fs.close(file); } catch (_) {} }
      try { if (fs.accessSync(path)) { await fs.unlink(path); } } catch (_) {}
      throw new Error((error as Error).message || '写入文件失败');
    }
  }

  static async exportFile(ctx: common.UIAbilityContext, path: string, name: string): Promise<string> {
    FileService.assertOwned(ctx, path);
    const uris = await new picker.DocumentViewPicker(ctx).save({ newFileNames: [FileService.cleanName(name)] });
    if (uris.length === 0) { throw new Error('已取消导出，结果仍保存在工作区'); }
    const target = await fs.open(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try { await fs.copyFile(path, target.fd); } finally { await fs.close(target); }
    return uris[0];
  }

  static async exportText(ctx: common.UIAbilityContext, name: string, content: string): Promise<string> {
    const path = await FileService.writeText(ctx, name, content);
    return FileService.exportFile(ctx, path, name);
  }

  static resolveShareUtd(name: string): string {
    const lower = (name || '').toLowerCase();
    const dot = lower.lastIndexOf('.');
    const ext = dot > 0 ? lower.substring(dot) : '';
    if (ext === '.md' || ext === '.markdown') {
      try {
        const resolved = uniformTypeDescriptor.getUniformDataTypeByFilenameExtension('.md');
        if (resolved && resolved.trim().length > 0) { return resolved; }
      } catch (_) {}
      return 'general.markdown';
    }
    if (ext === '.txt') { return 'general.plain-text'; }
    if (ext) {
      try {
        const resolved = uniformTypeDescriptor.getUniformDataTypeByFilenameExtension(ext);
        if (resolved && resolved.trim().length > 0) { return resolved; }
      } catch (_) {}
    }
    try { return uniformTypeDescriptor.UniformDataType.FILE; } catch (_) { return 'general.file'; }
  }

  static async share(ctx: common.UIAbilityContext, path: string, name: string): Promise<void> {
    FileService.assertOwned(ctx, path);
    const displayName = FileService.cleanName(name || path.substring(path.lastIndexOf('/') + 1));
    const diskName = path.substring(path.lastIndexOf('/') + 1);
    const shareUtd = FileService.resolveShareUtd(displayName);
    let targetUri = fileUri.getUriFromPath(path);
    let tempDir = '';
    let handedOff = false;
    try {
      if (ctx.cacheDir && displayName !== diskName) {
        tempDir = ctx.cacheDir + '/lumi_share_' + Date.now().toString() + '_' + (++FileService.counter).toString();
        fs.mkdirSync(tempDir);
        const copyPath = tempDir + '/' + displayName;
        await fs.copyFile(path, copyPath);
        targetUri = fileUri.getUriFromPath(copyPath);
      }
      const data = new systemShare.SharedData({ utd: shareUtd, uri: targetUri, title: displayName });
      await new systemShare.ShareController(data).show(ctx, { previewMode: systemShare.SharePreviewMode.DEFAULT, selectionMode: systemShare.SelectionMode.SINGLE });
      handedOff = true;
    } finally {
      if (!handedOff && tempDir && fs.accessSync(tempDir)) { try { await fs.rmdir(tempDir); } catch (_) {} }
    }
  }

  static async updateDetails(ctx: common.UIAbilityContext, file: WorkspaceFile): Promise<void> {
    FileService.assertOwned(ctx, file.path);
    const snapshot = JSON.parse(JSON.stringify(file)) as WorkspaceFile;
    const write = FileService.catalogWrites.then(async () => {
      const list = await FileService.readCatalog(ctx, true);
      const current = list.find((entry: WorkspaceFile) => entry.path === snapshot.path);
      if (!current) { throw new Error('文件已移除'); }
      // Keep stable paths and original extension so all attachments and history remain valid.
      const dot = current.name.lastIndexOf('.');
      const extension = dot > 0 && current.name.length - dot <= 20 && /^\.[A-Za-z0-9]+$/.test(current.name.substring(dot))
        ? current.name.substring(dot) : '';
      let targetName = snapshot.name.trim() || 'document';
      if (extension && !targetName.toLowerCase().endsWith(extension.toLowerCase())) { targetName += extension; }
      current.name = FileService.cleanName(targetName);
      current.collectionId = snapshot.collectionId || '';
      current.tags = (snapshot.tags || []).map((tag: string) => tag.trim().slice(0, 24)).filter((tag: string, i: number, all: string[]) => !!tag && all.indexOf(tag) === i).slice(0, 10);
      current.sourcePaths = snapshot.sourcePaths || [];
      current.role = snapshot.role || '';
      current.pageCount = snapshot.pageCount || 0;
      await StorageService.setValue('workspace', JSON.stringify(list));
    });
    FileService.catalogWrites = write.catch(() => {}); await write;
  }

  private static async assertUnreferenced(path: string): Promise<void> {
    const token = JSON.stringify(path);
    if ((await StorageService.getValue('material.packs', '[]')).includes(token)) {
      throw new Error('此文件已关联材料包，请先在材料清单中解除绑定');
    }
    for (const key of ['inventory.items', 'forms.responses', 'forms.autodraft']) {
      if ((await StorageService.getValue(key, 'null')).includes(token)) { throw new Error('此文件已关联物品或表单，请先解除附件关联'); }
    }
    const flows = JSON.parse(await StorageService.getValue('workbench.sessions', '[]')) as Object[];
    if (flows.some((entry: Object) => JSON.stringify(entry).includes(token) && !(entry as LumiFileFlowReference).finalPath)) {
      throw new Error('此文件属于未完成流程，请先完成或移除该流程记录');
    }
    if ((await StorageService.getValue('file.sessions', '[]')).includes(token)) { throw new Error('此文件属于工具草稿，请先继续处理或清除草稿'); }
    let pendingBackup = false;
    try {
      const deliveryRaw = await StorageService.getSetting('backup.delivery', '');
      if (deliveryRaw) {
        const delivery = JSON.parse(deliveryRaw) as LumiBackupDeliveryRef;
        if (delivery && delivery.path === path && !delivery.exportedAt) {
          pendingBackup = true;
        }
      }
    } catch (_) {}
    if (pendingBackup) {
      throw new Error('此文件是尚未导出的完整备份，请先完成导出或生成新的备份后再移除');
    }
  }

  static async remove(ctx: common.UIAbilityContext, file: WorkspaceFile): Promise<void> {
    await FileService.setTrash(ctx, file, true);
  }

  static async setTrash(ctx: common.UIAbilityContext, file: WorkspaceFile, trashed: boolean): Promise<void> {
    const write = FileService.catalogWrites.then(async () => {
      FileService.assertOwned(ctx, file.path);
      if (trashed) { await FileService.assertUnreferenced(file.path); }
      const list = await FileService.readCatalog(ctx, true);
      const current = list.find((entry: WorkspaceFile) => entry.path === file.path);
      if (!current) { throw new Error('文件已移除'); }
      current.trashedAt = trashed ? Date.now() : 0;
      await StorageService.setValue('workspace', JSON.stringify(list));
    });
    FileService.catalogWrites = write.catch(() => {}); await write;
  }

  static async deletePermanently(ctx: common.UIAbilityContext, file: WorkspaceFile): Promise<void> {
    const write = FileService.catalogWrites.then(async () => {
      await FileService.assertUnreferenced(file.path);
      const list = await FileService.readCatalog(ctx, true);
      const current = list.find((entry: WorkspaceFile) => entry.path === file.path);
      if (!current?.trashedAt) { throw new Error('请先将文件移入回收站'); }
      // Remove the index first. A filesystem failure leaves an unindexed copy, never a dangling live attachment.
      await StorageService.setValue('workspace', JSON.stringify(list.filter((entry: WorkspaceFile) => entry.path !== file.path)));
      try { await fs.unlink(file.path); }
      catch (error) { await StorageService.setValue('workspace', JSON.stringify(list)); throw new Error((error as Error).message || '永久删除未完成'); }
    });
    FileService.catalogWrites = write.catch(() => {}); await write;
  }

  static async organizeBatch(ctx: common.UIAbilityContext, targets: WorkspaceFile[], kind: string,
    tags: string[] = [], collectionId: string = ''): Promise<LumiOrganizeResult> {
    return FileService.withCatalogLock(ctx, async (list: WorkspaceFile[]) => {
      const outcome = new LumiOrganizeResult();
      let dirty = false;
      for (const selected of targets) {
        try {
          const current = list.find((file: WorkspaceFile): boolean => file.path === selected.path);
          if (!current) { throw new Error('文件已移除'); }
          if (kind === 'trash') {
            FileService.assertOwned(ctx, current.path);
            await FileService.assertUnreferenced(current.path);
            current.trashedAt = Date.now();
            dirty = true;
          } else if (kind === 'restore') {
            FileService.assertOwned(ctx, current.path);
            current.trashedAt = 0;
            dirty = true;
          } else if (kind === 'tags' || kind === 'collection') {
            if (current.trashedAt) { throw new Error('请先恢复文件'); }
            if (kind === 'tags') {
              const merged = (current.tags || []).concat(tags).map((tag: string): string => tag.trim().slice(0, 24))
                .filter((tag: string, index: number, all: string[]): boolean => !!tag && all.indexOf(tag) === index);
              if (merged.length > 10) { throw new Error('添加后超过每个文件 10 个标签的上限，请先整理现有标签'); }
              current.tags = merged;
            } else {
              current.collectionId = collectionId;
            }
            dirty = true;
          } else {
            throw new Error('不支持的批量操作');
          }
          outcome.succeeded.push(current.path);
        } catch (error) {
          outcome.failed.push({ name: selected.name, reason: (error as Error).message || '操作未完成' });
        }
      }
      if (dirty) {
        await StorageService.setValue('workspace', JSON.stringify(list));
      }
      return outcome;
    });
  }

  static mime(name: string): string {
    const dot = name.lastIndexOf('.');
    const ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (ext === 'pdf') { return 'application/pdf'; }
    if (ext === 'jpg' || ext === 'jpeg') { return 'image/jpeg'; }
    if (['png', 'webp', 'heic', 'gif'].includes(ext)) { return 'image/' + ext; }
    if (ext === 'lumibak') { return 'application/octet-stream'; }
    if (ext === 'xlsx') { return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'; }
    if (ext === 'json') { return 'application/json'; }
    if (ext === 'csv') { return 'text/csv'; }
    if (ext === 'zip') { return 'application/zip'; }
    if (ext === 'md' || ext === 'markdown') { return 'text/markdown'; }
    return 'text/plain';
  }

  static sizeLabel(size: number): string {
    return size >= 1024 * 1024 ? (size / (1024 * 1024)).toFixed(1) + ' MB' : (size / 1024).toFixed(1) + ' KB';
  }
}
