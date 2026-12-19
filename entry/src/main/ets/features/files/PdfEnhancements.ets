import { pdfService } from '@kit.PDFKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { taskpool } from '@kit.ArkTS';
import { openPDF, savePDF } from './NativeFileOperations';
import { computeSignaturePlacement, LumiPdfSecurityOptions, validatePdfSecurityOptions } from './PdfSecurityModels';

export class LumiPdfPageEdit {
  original: number = 0;
  rotation: number = 0;
  thumbnail: string = '';
}
export function validatePdfOrder(pages: LumiPdfPageEdit[], total: number): void {
  const ids = new Set<number>();
  if (!pages.length || pages.length > total) { throw new Error('至少保留一页'); }
  for (const page of pages) {
    if (!Number.isInteger(page.original) || page.original < 0 || page.original >= total || ids.has(page.original) ||
      ![0, 90, 180, 270].includes(page.rotation)) { throw new Error('页面顺序或旋转角度无效，请重新载入'); }
    ids.add(page.original);
  }
}
@Concurrent
export async function preparePdfPages(path: string, password: string, prefix: string): Promise<LumiPdfPageEdit[]> {
  const source = openPDF(path, password);
  const results: LumiPdfPageEdit[] = [];
  try {
    if (source.getPageCount() > 200) { throw new Error('可视化整理最多 200 页，请先提取所需范围'); }
    for (let i = 0; i < source.getPageCount(); i++) {
      if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
      const page = source.getPage(i);
      try {
        const pageW = page.getWidth();
        const pageH = page.getHeight();
        if (pageW <= 0 || pageH <= 0) { throw new Error('PDF 页面尺寸无效'); }
        const thumbW = Math.max(1, Math.min(160, Math.round(320 * pageW / pageH)));
        const thumbH = Math.max(1, Math.min(320, Math.round(pageH / pageW * thumbW)));
        const matrix = new pdfService.PdfMatrix(); matrix.x = 0; matrix.y = 0; matrix.width = thumbW; matrix.height = thumbH; matrix.rotate = 0;
        const pixel = page.getAreaPixelMap(matrix, thumbW, thumbH, false, true);
        if (!pixel) { throw new Error('页面缩略图渲染失败'); }
        let packer: image.ImagePacker | undefined = undefined;
        const thumbnail = prefix + '_' + i.toString() + '.jpg';
        try {
          packer = image.createImagePacker();
          const bytes = await packer.packToData(pixel, { format: 'image/jpeg', quality: 70 });
          const file = await fs.open(thumbnail, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
          try { await fs.write(file.fd, bytes); } finally { await fs.close(file); }
        } finally {
          try { await pixel.release(); } catch (_) {}
          if (packer) { try { await packer.release(); } catch (_) {} }
        }
        results.push({ original: i, rotation: 0, thumbnail: thumbnail });
      } finally { page.release(); }
    }
    return results;
  } finally { source.releaseDocument(); }
}
export function organizePdf(input: string, password: string, output: string, pages: LumiPdfPageEdit[]): void {
  const source = openPDF(input, password);
  try {
    const total = source.getPageCount(); validatePdfOrder(pages, total);
    const live: number[] = []; for (let i = 0; i < total; i++) { live.push(i); }
    for (let i = 0; i < pages.length; i++) {
      if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
      const position = live.indexOf(pages[i].original);
      // Only move backwards. SDK forward moves use a different destination convention.
      if (position !== i) { if (!source.movePage(position, i)) { throw new Error('页面移动失败'); } live.splice(i, 0, live.splice(position, 1)[0]); }
      const page = source.getPage(i);
      try { page.setRotation(((page.getRotation() + pages[i].rotation) % 360) as pdfService.RotationAngle); } finally { page.release(); }
    }
    if (pages.length < total) { source.deletePage(pages.length, total - pages.length); }
    savePDF(source, output, pages.length, password);
  } finally { source.releaseDocument(); }
}
/** Explicit image-based compression; the original remains unchanged. */
export async function compressPdf(input: string, password: string, output: string, targetBytes: number, quality: number): Promise<void> {
  const source = openPDF(input, password);
  let packer: image.ImagePacker | undefined = undefined;
  try {
    if (source.getPageCount() > 200) { throw new Error('压缩最多 200 页，请先拆分'); }
    packer = image.createImagePacker();
    const maxAttempts = targetBytes > 0 ? 4 : 1;
    for (let attempt = 0; attempt < maxAttempts; attempt++) {
      const target = new pdfService.PdfDocument();
      if (!target.createDocument(595, 842)) { throw new Error('无法创建压缩文档'); }
      try {
        for (let i = 0; i < source.getPageCount(); i++) {
          if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
          taskpool.Task.sendData(Math.round((attempt * source.getPageCount() + i) / (maxAttempts * source.getPageCount()) * 95));
          const page = source.getPage(i);
          const temporary = output + '_render.jpg';
          try {
            const width = page.getWidth(); const height = page.getHeight();
            if (width <= 0 || height <= 0) { throw new Error('PDF 页面尺寸无效'); }
            const scale = Math.min(2 * Math.pow(0.75, attempt), 2200 / Math.max(width, height));
            const renderW = Math.max(1, Math.round(width * scale));
            const renderH = Math.max(1, Math.round(height * scale));
            const matrix = new pdfService.PdfMatrix(); matrix.x = 0; matrix.y = 0; matrix.width = renderW; matrix.height = renderH; matrix.rotate = 0;
            const pixel = page.getAreaPixelMap(matrix, renderW, renderH, false, true);
            if (!pixel) { throw new Error('PDF 页面渲染失败'); }
            try {
              const bufferSize = Math.max(25 * 1024 * 1024, Math.min(128 * 1024 * 1024, renderW * renderH * 4 + 1024 * 1024));
              const bytes = await packer.packToData(pixel, { format: 'image/jpeg', quality: Math.max(10, Math.round(quality) - attempt * 15), bufferSize: bufferSize });
              const file = await fs.open(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
              try { await fs.write(file.fd, bytes); } finally { await fs.close(file); }
            } finally { try { await pixel.release(); } catch (_) {} }
            const inserted = target.insertBlankPage(i, width, height);
            try { inserted.addImageObject(temporary, 0, 0, width, height); } finally { inserted.release(); }
          } finally {
            try { page.release(); } catch (_) {}
            try { if (fs.accessSync(temporary)) { await fs.unlink(temporary); } } catch (_) {}
          }
        }
        target.deletePage(target.getPageCount() - 1, 1); savePDF(target, output, source.getPageCount());
      } finally { target.releaseDocument(); }
      if (!targetBytes || fs.statSync(output).size <= targetBytes) { break; }
    }
    if (fs.statSync(output).size >= fs.statSync(input).size) { throw new Error('原文件已较紧凑，本次压缩未减小体积。请保留原文件'); }
  } finally {
    try { source.releaseDocument(); } catch (_) {}
    if (packer) { try { await packer.release(); } catch (_) {} }
  }
}

export async function protectPdf(input: string, openPassword: string, output: string, sec: LumiPdfSecurityOptions): Promise<void> {
  validatePdfSecurityOptions(sec);
  const source = openPDF(input, openPassword);
  try {
    const total = source.getPageCount();
    if (total <= 0 || total > 200) { throw new Error('安全与签署最多支持 1–200 页的 PDF'); }
    if (sec.removeWatermark) {
      source.removeWatermark();
    }
    const watermark = sec.watermarkText.trim();
    if (watermark) {
      const hasNonAscii = /[^\x20-\x7E]/.test(watermark);
      if (hasNonAscii && !sec.fontPath) {
        throw new Error('未找到可用中文字体，请改用英文水印或检查系统字体');
      }
      const wm = new pdfService.TextWatermarkInfo();
      wm.watermarkType = pdfService.WatermarkType.WATERMARK_TEXT;
      wm.content = watermark;
      wm.textSize = Math.round(sec.watermarkSize);
      wm.textColor = sec.watermarkColorBgr;
      wm.opacity = sec.watermarkOpacity;
      wm.rotation = Math.round(sec.watermarkRotation);
      wm.scale = 1;
      wm.isOnTop = true;
      wm.horizontalAlignment = pdfService.WatermarkAlignment.WATERMARK_ALIGNMENT_HCENTER;
      wm.verticalAlignment = pdfService.WatermarkAlignment.WATERMARK_ALIGNMENT_VCENTER;
      wm.horizontalSpace = 0;
      wm.verticalSpace = 0;
      if (sec.fontPath) {
        const font = new pdfService.FontInfo();
        font.fontPath = sec.fontPath;
        font.fontName = sec.fontName || 'HarmonyOS Sans SC';
        wm.fontInfo = font;
      }
      source.addWatermark(wm, 0, total - 1, true, true);
    }
    if (sec.signatureImagePath) {
      if (sec.signaturePage > total) {
        throw new Error('签名页码超出文档总页数（共 ' + total.toString() + ' 页）');
      }
      const pageIndex = sec.signaturePage > 0 ? sec.signaturePage - 1 : total - 1;
      const sigSource = image.createImageSource(sec.signatureImagePath);
      if (!sigSource) { throw new Error('无法读取手写签名图片'); }
      let imgW = 240;
      let imgH = 100;
      try {
        const info = await sigSource.getImageInfo();
        if (info.size.width > 0 && info.size.height > 0) {
          imgW = info.size.width;
          imgH = info.size.height;
        }
      } finally {
        try { await sigSource.release(); } catch (_) {}
      }
      const page = source.getPage(pageIndex);
      try {
        const pageW = page.getWidth();
        const pageH = page.getHeight();
        if (pageW <= 0 || pageH <= 0) { throw new Error('PDF 页面尺寸无效'); }
        const rect = computeSignaturePlacement(pageW, pageH, imgW, imgH, sec.signaturePosition, sec.signatureScale);
        page.addImageObject(sec.signatureImagePath, rect.x, rect.y, rect.width, rect.height);
      } finally {
        page.release();
      }
    }
    let verifyPassword = openPassword;
    if (sec.securityMode === 'decrypt') {
      source.removeSecurity();
      verifyPassword = '';
    } else if (sec.securityMode === 'encrypt') {
      if (!source.setPdfPassword(sec.newPassword)) {
        throw new Error('设置 PDF 密码失败，请检查密码格式后重试');
      }
      verifyPassword = sec.newPassword;
    }
    savePDF(source, output, total, verifyPassword);
  } finally {
    try { source.releaseDocument(); } catch (_) {}
  }
}
