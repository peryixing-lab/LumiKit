import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { taskpool, util } from '@kit.ArkTS';
import { FileService, WorkspaceFile } from './FileService';
import { LumiBackup, BackupDocument, StorageService } from './StorageService';
import { InventoryItem, LocalAttachment } from '../features/inventory/InventoryModels';
import { FormResponse, FieldAnswer } from '../features/forms/FormModels';
import { LumiFormDraft } from '../features/forms/FormDrafts';
import { LumiCollection, validCollection } from '../features/workbench/WorkbenchModels';
import { WorkbenchStore } from '../features/workbench/WorkbenchStore';
import { validateBackupDocument } from './BackupValidation';
import { LumiMaterialPack, LumiMaterialItem } from '../features/materials/MaterialPackModels';

export class LumiBackupEntry {
  source: string = '';
  name: string = '';
  size: number = 0;
  crc: number = 0;
  details?: WorkspaceFile;
}
export class LumiPortableManifest {
  format: string = 'LumiKit.complete';
  version: number = 2;
  createdAt: number = Date.now();
  metadata: string = '';
  metadataCrc: number = 0;
  files: LumiBackupEntry[] = [];
}

/** Manifest parsing is CPU-heavy at the 8 MB cap, so keep it off the UI thread. */
@Concurrent
function parseManifestText(text: string): LumiPortableManifest {
  return JSON.parse(text) as LumiPortableManifest;
}

@Concurrent
function parseBackupMetadata(text: string): LumiBackup {
  return JSON.parse(text) as LumiBackup;
}

const LUMI_CRC_TABLE: Uint32Array = (() => {
  const table = new Uint32Array(256);
  for (let index = 0; index < 256; index++) {
    let part = index;
    for (let bit = 0; bit < 8; bit++) { part = (part >>> 1) ^ ((part & 1) ? 0xedb88320 : 0); }
    table[index] = part >>> 0;
  }
  return table;
})();

export function lumiCrc(bytes: Uint8Array, previous: number = 0): number {
  let crc = previous ^ 0xffffffff;
  for (let i = 0; i < bytes.length; i++) { crc = (crc >>> 8) ^ LUMI_CRC_TABLE[(crc ^ bytes[i]) & 255]; }
  return (crc ^ 0xffffffff) >>> 0;
}

function utf8Bytes(text: string): Uint8Array {
  if (!text) { return new Uint8Array(0); }
  return new util.TextEncoder().encodeInto(text) || new Uint8Array(0);
}

export function validatePortableManifest(manifest: LumiPortableManifest, payloadSize: number): void {
  if (!manifest || manifest.format !== 'LumiKit.complete' || manifest.version !== 2 ||
    typeof manifest.metadata !== 'string' || !manifest.metadata || !Array.isArray(manifest.files) || manifest.files.length > 10000) {
    throw new Error('这不是支持的完整备份');
  }
  const encodedMetadata = utf8Bytes(manifest.metadata);
  if (encodedMetadata.length > 4 * 1024 * 1024 || lumiCrc(encodedMetadata) !== manifest.metadataCrc) {
    throw new Error('备份资料校验失败');
  }
  let metadata: LumiBackup;
  try {
    metadata = JSON.parse(manifest.metadata) as LumiBackup;
  } catch (_) {
    throw new Error('备份资料无效');
  }
  if (!metadata || metadata.format !== 'LumiKit.metadata' || metadata.version !== 1 ||
    !Array.isArray(metadata.documents) || metadata.documents.length > 10000 ||
    !Array.isArray(metadata.history) || metadata.history.length > 10000) {
    throw new Error('备份资料无效');
  }
  const seenKeys = new Set<string>();
  for (const document of metadata.documents) {
    if (!document || typeof document.key !== 'string' || typeof document.value !== 'string' ||
      document.key.length > 200 || seenKeys.has(document.key) || !validateBackupDocument(document.key, document.value)) {
      throw new Error('备份资料校验失败');
    }
    seenKeys.add(document.key);
  }
  const sources = new Set<string>();
  let total = 0;
  for (const entry of manifest.files) {
    if (!entry || typeof entry.source !== 'string' || !entry.source || sources.has(entry.source) ||
      typeof entry.name !== 'string' || !entry.name || !Number.isSafeInteger(entry.size) || entry.size < 0 ||
      entry.size > 1024 * 1024 * 1024 || !Number.isInteger(entry.crc) || entry.crc < 0 || entry.crc > 0xffffffff) {
      throw new Error('备份文件清单无效');
    }
    if (entry.details) {
      const detail = entry.details;
      if ((detail.trashedAt !== undefined && (!Number.isFinite(detail.trashedAt) || detail.trashedAt < 0)) ||
        (detail.collectionId !== undefined && typeof detail.collectionId !== 'string') ||
        (detail.role !== undefined && !['', 'source', 'intermediate', 'final'].includes(detail.role)) ||
        (detail.pageCount !== undefined && (!Number.isInteger(detail.pageCount) || detail.pageCount < 0)) ||
        (detail.tags !== undefined && (!Array.isArray(detail.tags) || detail.tags.length > 10 || !detail.tags.every((tag: string) => typeof tag === 'string' && tag.length <= 24))) ||
        (detail.sourcePaths !== undefined && (!Array.isArray(detail.sourcePaths) || detail.sourcePaths.length > 200 || !detail.sourcePaths.every((path: string) => typeof path === 'string')))) {
        throw new Error('备份文件关联信息无效');
      }
    }
    sources.add(entry.source); total += entry.size;
  }
  if (total !== payloadSize || total > 1024 * 1024 * 1024) { throw new Error('备份长度不符或超过 1 GB'); }
  for (const document of metadata.documents) {
    if (document.key === 'material.packs') {
      for (const pack of JSON.parse(document.value) as LumiMaterialPack[]) {
        if (pack.items.some((item: LumiMaterialItem): boolean => !!item.path && !sources.has(item.path))) { throw new Error('材料包包含未打包的文件，请重新关联后备份'); }
      }
    } else if (document.key === 'inventory.items') {
      for (const item of JSON.parse(document.value) as InventoryItem[]) {
        if (item.attachments.some((att: LocalAttachment): boolean => !!att.path && !sources.has(att.path))) { throw new Error('物品包含未打包的附件，请重新关联后备份'); }
      }
    } else if (document.key === 'forms.responses') {
      for (const response of JSON.parse(document.value) as FormResponse[]) {
        for (const answer of response.answers) {
          if (answer.attachments.some((att: LocalAttachment): boolean => !!att.path && !sources.has(att.path))) { throw new Error('表单回答包含未打包的附件，请重新关联后备份'); }
        }
      }
    } else if (document.key === 'forms.autodraft') {
      const draft = JSON.parse(document.value) as LumiFormDraft;
      if (draft) {
        for (const answer of draft.answers) {
          if (answer.attachments.some((att: LocalAttachment): boolean => !!att.path && !sources.has(att.path))) { throw new Error('表单草稿包含未打包的附件，请重新关联后备份'); }
        }
      }
    }
  }
}

function remapDocuments(backup: LumiBackup, pathMap: Map<string, string>): void {
  for (const document of backup.documents) {
    if (document.key === 'inventory.items') {
      const items = JSON.parse(document.value) as InventoryItem[];
      for (const item of items) {
        for (const att of item.attachments) {
          if (att.path) { att.path = pathMap.get(att.path) || att.path; }
        }
      }
      document.value = JSON.stringify(items);
    } else if (document.key === 'forms.responses') {
      const responses = JSON.parse(document.value) as FormResponse[];
      for (const response of responses) {
        for (const answer of response.answers) {
          for (const att of answer.attachments) {
            if (att.path) { att.path = pathMap.get(att.path) || att.path; }
          }
        }
      }
      document.value = JSON.stringify(responses);
    } else if (document.key === 'forms.autodraft') {
      const draft = JSON.parse(document.value) as LumiFormDraft;
      if (draft) {
        for (const answer of draft.answers) {
          for (const att of answer.attachments) {
            if (att.path) { att.path = pathMap.get(att.path) || att.path; }
          }
        }
        document.value = JSON.stringify(draft);
      }
    } else if (document.key === 'material.packs') {
      const packs = JSON.parse(document.value) as LumiMaterialPack[];
      for (const pack of packs) {
        for (const item of pack.items) {
          if (item.path) { item.path = pathMap.get(item.path) || item.path; }
        }
      }
      document.value = JSON.stringify(packs);
    }
  }
}

/** A bounded streaming container: magic + manifest length + UTF-8 manifest + file bytes. */
export class PortableBackup {
  private static readonly MAGIC: string = 'LUMIBAK2\n';
  private static async readExactly(fd: number, length: number): Promise<ArrayBuffer> {
    const result = new Uint8Array(length);
    let position = 0;
    while (position < length) {
      const buffer = new ArrayBuffer(length - position);
      const count = await fs.read(fd, buffer);
      if (count <= 0) { throw new Error('备份不完整，请重新选择'); }
      result.set(new Uint8Array(buffer, 0, count), position); position += count;
    }
    return result.buffer;
  }
  private static async skipExactly(fd: number, length: number): Promise<void> {
    let remaining = length;
    const scratch = new ArrayBuffer(Math.min(256 * 1024, Math.max(1, remaining)));
    while (remaining > 0) {
      const chunkSize = Math.min(scratch.byteLength, remaining);
      const buffer = chunkSize === scratch.byteLength ? scratch : new ArrayBuffer(chunkSize);
      const count = await fs.read(fd, buffer);
      if (count <= 0) { throw new Error('备份不完整，请重新选择'); }
      remaining -= count;
    }
  }
  private static async writeAll(fd: number, data: ArrayBuffer): Promise<void> {
    let position = 0;
    while (position < data.byteLength) {
      const count = await fs.write(fd, data.slice(position));
      if (count <= 0) { throw new Error('备份写入失败，可能存储空间不足'); }
      position += count;
    }
  }
  private static async checksum(path: string): Promise<number> {
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    let crc = 0;
    try {
      const buffer = new ArrayBuffer(256 * 1024);
      let count = await fs.read(file.fd, buffer);
      while (count > 0) { crc = lumiCrc(new Uint8Array(buffer, 0, count), crc); count = await fs.read(file.fd, buffer); }
    } finally { await fs.close(file); }
    return crc;
  }
  static async create(ctx: common.UIAbilityContext, progress: (message: string) => void): Promise<WorkspaceFile> {
    const manifest = new LumiPortableManifest();
    manifest.metadata = await StorageService.exportBackup();
    manifest.metadataCrc = lumiCrc(utf8Bytes(manifest.metadata));
    const files = (await FileService.list(ctx, true)).filter((entry: WorkspaceFile) => !entry.name.toLowerCase().endsWith('.lumibak'));
    const metadata = JSON.parse(manifest.metadata) as LumiBackup;
    const attachments: LocalAttachment[] = [];
    const materialPaths: string[] = [];
    for (const document of metadata.documents) {
      if (document.key === 'inventory.items') { for (const item of JSON.parse(document.value) as InventoryItem[]) { attachments.push(...item.attachments); } }
      if (document.key === 'forms.responses') { for (const response of JSON.parse(document.value) as FormResponse[]) { for (const answer of response.answers) { attachments.push(...answer.attachments); } } }
      if (document.key === 'forms.autodraft') { const draft = JSON.parse(document.value) as LumiFormDraft; if (draft) { for (const answer of draft.answers) { attachments.push(...answer.attachments); } } }
      if (document.key === 'material.packs') { for (const pack of JSON.parse(document.value) as LumiMaterialPack[]) { for (const item of pack.items) { if (item.path) { materialPaths.push(item.path); } } } }
    }
    const missing = attachments.filter((attachment: LocalAttachment) => !files.some((file: WorkspaceFile) => file.path === attachment.path));
    if (missing.length) { throw new Error('有 ' + missing.length.toString() + ' 个附件缺失，请重新导入并关联后再完整备份'); }
    if (materialPaths.some((path: string): boolean => !files.some((file: WorkspaceFile): boolean => file.path === path))) {
      throw new Error('材料包中有文件缺失，请重新关联或解除关联后再完整备份');
    }
    const total = files.reduce((sum: number, entry: WorkspaceFile) => sum + entry.size, 0);
    if (total > 1024 * 1024 * 1024) { throw new Error('完整备份上限为 1 GB，请先导出并清理较大的处理结果'); }
    for (let i = 0; i < files.length; i++) {
      progress('检查文件 ' + (i + 1).toString() + '/' + files.length.toString());
      const entry = new LumiBackupEntry();
      entry.source = files[i].path; entry.name = files[i].name; entry.size = files[i].size;
      entry.details = files[i];
      entry.crc = await PortableBackup.checksum(files[i].path); manifest.files.push(entry);
    }
    const encoded = utf8Bytes(JSON.stringify(manifest));
    if (encoded.length > 8 * 1024 * 1024) { throw new Error('备份清单过大'); }
    const header = new Uint8Array(13);
    header.set(utf8Bytes(PortableBackup.MAGIC));
    new DataView(header.buffer).setUint32(9, encoded.length, true);
    const name = '集萤_完整备份_' + Date.now().toString() + '.lumibak';
    const path = FileService.outputPath(ctx, name);
    const target = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    let closed = false;
    let complete = false;
    try {
      await PortableBackup.writeAll(target.fd, header.buffer.slice(header.byteOffset, header.byteOffset + header.byteLength) as ArrayBuffer);
      await PortableBackup.writeAll(target.fd, encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength) as ArrayBuffer);
      for (let i = 0; i < files.length; i++) {
        progress('备份文件 ' + (i + 1).toString() + '/' + files.length.toString());
        const source = await fs.open(files[i].path, fs.OpenMode.READ_ONLY);
        let crc = 0; let copied = 0;
        try {
          const buffer = new ArrayBuffer(256 * 1024);
          let count = await fs.read(source.fd, buffer);
          while (count > 0) {
            copied += count; crc = lumiCrc(new Uint8Array(buffer, 0, count), crc);
            await PortableBackup.writeAll(target.fd, buffer.slice(0, count)); count = await fs.read(source.fd, buffer);
          }
        } finally { await fs.close(source); }
        if (copied !== files[i].size || crc !== manifest.files[i].crc) { throw new Error('备份期间文件发生变化，请重试'); }
      }
      await fs.close(target);
      closed = true;
      const registered = await FileService.register(ctx, path, name);
      complete = true;
      return registered;
    } finally {
      if (!closed) { try { await fs.close(target); } catch (_) {} }
      if (!complete && fs.accessSync(path)) { try { await fs.unlink(path); } catch (_) {} }
    }
  }
  static async inspect(ctx: common.UIAbilityContext, path: string): Promise<LumiPortableManifest> {
    FileService.assertOwnedOrTempBackup(ctx, path);
    const source = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const header = await PortableBackup.readExactly(source.fd, 13);
      if (new util.TextDecoder().decodeToString(new Uint8Array(header, 0, 9)) !== PortableBackup.MAGIC) { throw new Error('备份格式不支持'); }
      const length = new DataView(header).getUint32(9, true);
      if (length < 2 || length > 8 * 1024 * 1024) { throw new Error('备份清单长度无效'); }
      const bytes = await PortableBackup.readExactly(source.fd, length);
      const text = new util.TextDecoder().decodeToString(new Uint8Array(bytes));
      let manifest: LumiPortableManifest;
      try {
        manifest = await taskpool.execute(parseManifestText, text) as LumiPortableManifest;
      } catch (_) {
        throw new Error('备份清单解析失败');
      }
      validatePortableManifest(manifest, fs.statSync(path).size - 13 - length);
      return manifest;
    } finally { await fs.close(source); }
  }
  static async restore(ctx: common.UIAbilityContext, path: string, progress: (message: string) => void): Promise<void> {
    const manifest = await PortableBackup.inspect(ctx, path);
    const source = await fs.open(path, fs.OpenMode.READ_ONLY);
    const created: string[] = [];
    let committed = false;
    try {
      const header = await PortableBackup.readExactly(source.fd, 13);
      if (new util.TextDecoder().decodeToString(new Uint8Array(header, 0, 9)) !== PortableBackup.MAGIC) { throw new Error('备份格式不支持'); }
      const length = new DataView(header).getUint32(9, true);
      if (length < 2 || length > 8 * 1024 * 1024) { throw new Error('备份清单长度无效'); }
      await PortableBackup.skipExactly(source.fd, length);
      const pathMap = new Map<string, string>();
      const restored: WorkspaceFile[] = [];
      for (let i = 0; i < manifest.files.length; i++) {
        const entry = manifest.files[i];
        progress('恢复文件 ' + (i + 1).toString() + '/' + manifest.files.length.toString());
        const output = FileService.outputPath(ctx, entry.name); created.push(output);
        const target = await fs.open(output, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        let remaining = entry.size; let crc = 0;
        try {
          while (remaining > 0) {
            const data = await PortableBackup.readExactly(source.fd, Math.min(256 * 1024, remaining));
            crc = lumiCrc(new Uint8Array(data), crc); await PortableBackup.writeAll(target.fd, data); remaining -= data.byteLength;
          }
        } finally { await fs.close(target); }
        if (crc !== entry.crc) { throw new Error('文件校验失败：' + entry.name + '。原有资料未被替换'); }
        pathMap.set(entry.source, output);
        restored.push({ id: output.substring(output.lastIndexOf('/') + 1), name: FileService.cleanName(entry.name), path: output, size: entry.size,
          mime: FileService.mime(entry.name), createdAt: manifest.createdAt,
          trashedAt: entry.details?.trashedAt || 0, collectionId: entry.details?.collectionId || '',
          tags: entry.details?.tags || [], role: entry.details?.role || '', pageCount: entry.details?.pageCount || 0,
          sourcePaths: entry.details?.sourcePaths || [] });
      }
      for (const restoredFile of restored) {
        restoredFile.sourcePaths = (restoredFile.sourcePaths || []).map((sourcePath: string): string => {
          return pathMap.get(sourcePath) || '';
        }).filter((sourcePath: string) => !!sourcePath);
      }
      const finalBackup = await taskpool.execute(parseBackupMetadata, manifest.metadata) as LumiBackup;
      remapDocuments(finalBackup, pathMap);
      for (const record of finalBackup.history) {
        record.outputPath = record.outputPath ? (pathMap.get(record.outputPath) || '') : '';
      }
      await FileService.withCatalogLock(ctx, async (existingWorkspace: WorkspaceFile[]) => {
        await WorkbenchStore.withLock(async () => {
          // Existing workspace files remain after restore, so preserve their collection labels too.
          const collectionDocument = finalBackup.documents.find((document: BackupDocument) => document.key === 'workspace.collections');
          if (collectionDocument) {
            const incoming = JSON.parse(collectionDocument.value) as LumiCollection[];
            const existing = JSON.parse(await StorageService.getValue('workspace.collections', '[]')) as LumiCollection[];
            if (!Array.isArray(existing) || !existing.every(validCollection)) { throw new Error('当前资料集合无法读取，未覆盖已有资料'); }
            collectionDocument.value = JSON.stringify(incoming.concat(existing.filter((entry: LumiCollection) => !incoming.some((item: LumiCollection) => item.id === entry.id))));
          }
          const metadata = JSON.stringify(finalBackup);
          const catalog = restored.concat(existingWorkspace);
          await StorageService.restoreBackup(metadata, [{ key: 'workspace', value: JSON.stringify(catalog) }]);
        });
      });
      committed = true;
    } finally {
      try { await fs.close(source); } catch (_) {}
      if (!committed) {
        for (const output of created) {
          try { if (fs.accessSync(output)) { await fs.unlink(output); } } catch (_) {}
        }
      }
    }
  }
}
