import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { taskpool } from '@kit.ArkTS';

function compressionExifRotation(orientation: string): number {
  const text = orientation.trim().toLowerCase();
  if (!text) { return 0; }
  if (text === '3' || text === 'bottom-right' || text.includes('180')) { return 180; }
  if (text === '8' || text === 'left-bottom' || text.includes('270')) { return 270; }
  if (text === '6' || text === 'right-top' || text.includes('90')) { return 90; }
  return 0;
}

/** Bounded search. Never publish a larger file; keep the original untouched. */
export async function compressImage(input: string, output: string, format: string, quality: number,
  width: number, targetBytes: number): Promise<boolean> {
  if (!['image/jpeg', 'image/webp'].includes(format)) { throw new Error('图片压缩请选择 JPEG 或 WebP'); }
  const source = image.createImageSource(input);
  if (!source) { throw new Error('无法读取图片，请确认文件完整且格式受支持'); }
  let packer: image.ImagePacker | undefined = undefined;
  let saved = false;
  try {
    const info = await source.getImageInfo();
    if (info.size.width <= 0 || info.size.height <= 0) { throw new Error('图片尺寸无效'); }
    if (info.size.width * info.size.height > 40000000) { throw new Error('图片超过 4,000 万像素，请先缩小再导入'); }
    if (await source.getFrameCount() > 1) { throw new Error('动态图片暂不支持压缩，请选择静态图片'); }
    let orientation = '';
    try { orientation = await source.getImageProperty(image.PropertyKey.ORIENTATION); } catch (_) {}
    const angle = compressionExifRotation(orientation);
    const rotated = angle === 90 || angle === 270;
    const visualWidth = rotated ? info.size.height : info.size.width;
    const visualHeight = rotated ? info.size.width : info.size.height;
    const baseWidth = width > 0 ? Math.min(width, visualWidth) : visualWidth;
    let bestSize = fs.statSync(input).size;
    packer = image.createImagePacker();
    const scaleSteps = targetBytes > 0 ? 4 : 1;
    const qualitySteps = targetBytes > 0 && format !== 'image/webp' ? 3 : 1;
    for (let scaleStep = 0; scaleStep < scaleSteps; scaleStep++) {
      if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
      const outVisualWidth = Math.max(1, Math.round(baseWidth * Math.pow(0.75, scaleStep)));
      const outVisualHeight = Math.max(1, Math.round(visualHeight * outVisualWidth / visualWidth));
      const desiredWidth = rotated ? outVisualHeight : outVisualWidth;
      const desiredHeight = rotated ? outVisualWidth : outVisualHeight;
      const pixel = await source.createPixelMap({ desiredSize: { width: desiredWidth, height: desiredHeight } });
      try {
        if (angle > 0) { try { await pixel.rotate(angle); } catch (_) {} }
        const bufferSize = Math.max(25 * 1024 * 1024, Math.min(128 * 1024 * 1024, outVisualWidth * outVisualHeight * 4 + 1024 * 1024));
        for (let qualityStep = 0; qualityStep < qualitySteps; qualityStep++) {
          if (taskpool.Task.isCanceled()) { throw new Error('任务已取消'); }
          const bytes = await packer.packToData(pixel, {
            format: format,
            quality: Math.max(1, Math.round(quality) - qualityStep * 20),
            bufferSize: bufferSize
          });
          if (bytes.byteLength < bestSize) {
            const file = fs.openSync(output, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
            try { fs.writeSync(file.fd, bytes); } finally { fs.closeSync(file); }
            bestSize = bytes.byteLength; saved = true;
          }
          if (saved && (!targetBytes || bestSize <= targetBytes)) { return true; }
        }
      } finally { try { await pixel.release(); } catch (_) {} }
    }
    return saved;
  } finally {
    try { await source.release(); } catch (_) {}
    if (packer) { try { await packer.release(); } catch (_) {} }
  }
}
