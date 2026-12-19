import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { taskpool } from '@kit.ArkTS';
import { encodeImage, savePDF } from './NativeFileOperations';
import { compressImage } from './ImageCompression';
import { compressPdf } from './PdfEnhancements';

export interface LumiMaterialFixArgs {
  input: string;
  output: string;
  toolId: string;
  format: string;
  quality: number;
  targetBytes: number;
}

@Concurrent
export async function executeMaterialFix(args: LumiMaterialFixArgs): Promise<string> {
  const unlinkQuietly = (targetPath: string): void => {
    try {
      if (targetPath && fs.accessSync(targetPath)) { fs.unlinkSync(targetPath); }
    } catch (_) {}
  };
  const copyReplace = (sourcePath: string, targetPath: string): void => {
    const src = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
    try {
      const dst = fs.openSync(targetPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try { fs.copyFileSync(src.fd, dst.fd); } finally { fs.closeSync(dst); }
    } finally {
      fs.closeSync(src);
    }
  };

  const tempFiles: string[] = [];
  try {
    if (args.toolId === 'image-compress') {
      const ok = await compressImage(args.input, args.output, args.format, args.quality, 0, args.targetBytes);
      if (!ok) {
        throw new Error('原图已较紧凑，无法再缩小体积；请点「处理文件」手动调整宽度或格式');
      }
      return args.output;
    }

    if (args.toolId === 'image-convert') {
      if (args.format === 'image/png') {
        if (args.targetBytes > 0) {
          const widths: number[] = [0, 1920, 1440, 1080, 720, 480, 320];
          let bestPath = '';
          let bestSize = Number.MAX_SAFE_INTEGER;
          for (let i = 0; i < widths.length; i++) {
            if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
            const candidate = args.output + '_png_' + i.toString() + '.png';
            tempFiles.push(candidate);
            await encodeImage(args.input, candidate, 'image/png', 100, widths[i]);
            const size = fs.statSync(candidate).size;
            if (size < bestSize) {
              bestSize = size;
              bestPath = candidate;
            }
            if (size <= args.targetBytes) { break; }
          }
          if (bestPath) {
            copyReplace(bestPath, args.output);
          }
          return args.output;
        }
        await encodeImage(args.input, args.output, 'image/png', 100, 0);
        return args.output;
      }

      await encodeImage(args.input, args.output, args.format, args.quality, 0);
      if (args.targetBytes > 0 && fs.statSync(args.output).size > args.targetBytes) {
        const compressedTemp = args.output + '_fit';
        tempFiles.push(compressedTemp);
        try {
          const ok = await compressImage(args.output, compressedTemp, args.format, args.quality, 0, args.targetBytes);
          if (ok && fs.statSync(compressedTemp).size < fs.statSync(args.output).size) {
            copyReplace(compressedTemp, args.output);
          }
        } catch (_) {}
      }
      return args.output;
    }

    if (args.toolId === 'images-pdf') {
      const target = new pdfService.PdfDocument();
      if (!target.createDocument(595, 842)) { throw new Error('无法创建 PDF'); }
      const tempImg = args.output + '_img.jpg';
      tempFiles.push(tempImg);
      let source: image.ImageSource | undefined = undefined;
      try {
        await encodeImage(args.input, tempImg, 'image/jpeg', args.quality, 2400);
        source = image.createImageSource(tempImg);
        if (!source) { throw new Error('无法读取已编码图片'); }
        const info = await source.getImageInfo();
        if (info.size.width <= 0 || info.size.height <= 0) { throw new Error('图片尺寸无效'); }
        const ratio = Math.min(547 / info.size.width, 794 / info.size.height);
        const width = info.size.width * ratio;
        const height = info.size.height * ratio;
        const page = target.insertBlankPage(0, 595, 842);
        try {
          page.addImageObject(tempImg, (595 - width) / 2, (842 - height) / 2, width, height);
        } finally {
          page.release();
        }
        target.deletePage(target.getPageCount() - 1, 1);
        savePDF(target, args.output, 1);
      } finally {
        if (source) { try { await source.release(); } catch (_) {} }
        target.releaseDocument();
      }

      if (args.targetBytes > 0 && fs.statSync(args.output).size > args.targetBytes) {
        const compressedPdf = args.output + '_fit.pdf';
        tempFiles.push(compressedPdf);
        try {
          await compressPdf(args.output, '', compressedPdf, args.targetBytes, 75);
          if (fs.statSync(compressedPdf).size < fs.statSync(args.output).size) {
            copyReplace(compressedPdf, args.output);
          }
        } catch (_) {}
      }
      return args.output;
    }

    if (args.toolId === 'pdf-compress') {
      await compressPdf(args.input, '', args.output, args.targetBytes, args.quality);
      return args.output;
    }

    throw new Error('不支持的自动修正操作');
  } catch (error) {
    unlinkQuietly(args.output);
    throw new Error((error as Error).message || '自动修正失败，请重试');
  } finally {
    for (let i = 0; i < tempFiles.length; i++) {
      unlinkQuietly(tempFiles[i]);
    }
  }
}
