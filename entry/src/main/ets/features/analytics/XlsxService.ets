import { fileIo as fs } from '@kit.CoreFileKit';
import { readXmlEntry } from './XlsxArchive';
import { taskpool } from '@kit.ArkTS';
import { LumiZipEntry, LumiXlsxSheet, safeZipEntries, xlsxAttribute, xlsxDateStyles, xlsxSharedStrings, xlsxSheetCsv } from './XlsxParser';

@Concurrent
export async function readXlsx(path: string): Promise<LumiXlsxSheet[]> {
  const sheetRelId = (tag: string): string => {
    const match = /(?:^|\s)(?:[A-Za-z_][\w.-]*:)?id=(?:"([^"]*)"|'([^']*)')/.exec(tag);
    return match ? (match[1] !== undefined ? match[1] : (match[2] || '')) : '';
  };
  const normalizeWorkbookTarget = (rawTarget: string): string => {
    let target = rawTarget.trim().replace(/\\/g, '/');
    while (target.startsWith('./')) { target = target.substring(2); }
    if (target.startsWith('/')) { target = target.substring(1); }
    if (target.startsWith('../')) { target = target.substring(3); }
    if (!target.startsWith('xl/')) { target = 'xl/' + target; }
    return target;
  };
  const fileSize = fs.statSync(path).size;
  if (fileSize <= 0 || fileSize > 20 * 1024 * 1024) { throw new Error('Excel 文件请控制在 20 MB 以内'); }
  const file = await fs.open(path, fs.OpenMode.READ_ONLY);
  let bytes: Uint8Array;
  try {
    bytes = new Uint8Array(fileSize);
    let position = 0;
    while (position < bytes.length) {
      const buffer = new ArrayBuffer(bytes.length - position); const count = await fs.read(file.fd, buffer);
      if (count <= 0) { throw new Error('Excel 文件不完整'); } bytes.set(new Uint8Array(buffer, 0, count), position); position += count;
    }
  } finally { await fs.close(file); }
  const entries = safeZipEntries(bytes);
  const workbook = await readXmlEntry(bytes, entries, 'xl/workbook.xml');
  const rels = await readXmlEntry(bytes, entries, 'xl/_rels/workbook.xml.rels');
  if (/<!DOCTYPE|<!ENTITY/i.test(workbook + rels)) { throw new Error('Excel 结构无效'); }
  const shared = xlsxSharedStrings(await readXmlEntry(bytes, entries, 'xl/sharedStrings.xml', true));
  const styles = xlsxDateStyles(await readXmlEntry(bytes, entries, 'xl/styles.xml', true));
  const targets = new Map<string, string>();
  const targetTypes = new Map<string, string>();
  const relPattern = /<(?:\w+:)?Relationship\s([^>]+)>/g; let relation = relPattern.exec(rels);
  while (relation) {
    if (xlsxAttribute(relation[1], 'TargetMode') !== 'External') {
      const relId = xlsxAttribute(relation[1], 'Id');
      targets.set(relId, xlsxAttribute(relation[1], 'Target'));
      targetTypes.set(relId, xlsxAttribute(relation[1], 'Type'));
    }
    relation = relPattern.exec(rels);
  }
  const xmlCache = new Map<string, string>();
  const results: LumiXlsxSheet[] = []; const sheetPattern = /<(?:\w+:)?sheet\s([^>]+)>/g; let sheet = sheetPattern.exec(workbook);
  const date1904 = /date1904=["'](?:1|true)["']/.test(workbook);
  while (sheet) {
    const name = xlsxAttribute(sheet[1], 'name'); const relId = sheetRelId(sheet[1]);
    const target = targets.get(relId) || '';
    const relType = targetTypes.get(relId) || '';
    const relative = target ? normalizeWorkbookTarget(target) : '';
    if (relative && (relType.endsWith('/chartsheet') || relType.endsWith('/dialogsheet') || relType.endsWith('/macrosheet') ||
      /^xl\/(?:chartsheets|dialogsheets|macrosheets)\//.test(relative))) {
      sheet = sheetPattern.exec(workbook);
      continue;
    }
    if (!/^xl\/worksheets\/[A-Za-z0-9_.-]+\.xml$/.test(relative) || !entries.some((entry: LumiZipEntry) => entry.name === relative)) {
      throw new Error('工作表路径无效');
    }
    if (results.length >= 30) { throw new Error('工作簿最多支持 30 张工作表'); }
    let sheetXml = xmlCache.get(relative);
    if (sheetXml === undefined) {
      sheetXml = await readXmlEntry(bytes, entries, relative);
      xmlCache.set(relative, sheetXml);
    }
    const csv = xlsxSheetCsv(sheetXml, shared, styles, date1904);
    results.push({ name: name, csv: csv });
    sheet = sheetPattern.exec(workbook);
  }
  if (!results.length) { throw new Error('未找到工作表'); } return results;
}
