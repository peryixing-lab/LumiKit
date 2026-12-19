import { LumiMaterialItem, materialItemStatus } from './MaterialPackModels';

export class LumiMaterialFixPlan {
  supported: boolean = false;
  toolId: string = '';
  targetFormat: string = '';
  extension: string = '';
  quality: number = 82;
  targetBytes: number = 0;
  summary: string = '';
  reason: string = '';
}

export function planMaterialAutoFix(
  item: LumiMaterialItem,
  fileName: string,
  fileMime: string,
  fileSize: number
): LumiMaterialFixPlan {
  const plan = new LumiMaterialFixPlan();
  const status = materialItemStatus(item, fileName, fileSize);
  if (status === '待添加' || status === '已准备') {
    return plan;
  }

  const limitBytes = item.maxMB ? Math.floor(Number(item.maxMB) * 1024 * 1024) : 0;
  const format = item.format || 'any';

  if (fileMime.startsWith('image/')) {
    if (format === 'pdf') {
      plan.supported = true;
      plan.toolId = 'images-pdf';
      plan.targetFormat = 'application/pdf';
      plan.extension = 'pdf';
      plan.quality = 85;
      plan.targetBytes = limitBytes;
      plan.summary = limitBytes > 0
        ? '转为 PDF 并压缩至 ' + item.maxMB + ' MB 以内'
        : '将图片转为 PDF';
      return plan;
    }

    if (format === 'png') {
      plan.supported = true;
      plan.toolId = 'image-convert';
      plan.targetFormat = 'image/png';
      plan.extension = 'png';
      plan.quality = 100;
      plan.targetBytes = limitBytes;
      plan.summary = limitBytes > 0
        ? '转为 PNG 并缩放到 ' + item.maxMB + ' MB 以内'
        : '转为无损 PNG 格式';
      return plan;
    }

    if (['jpeg', 'webp', 'image', 'any'].includes(format)) {
      let targetFormat = 'image/jpeg';
      let ext = 'jpg';
      if (format === 'webp' || (['image', 'any'].includes(format) && fileMime === 'image/webp')) {
        targetFormat = 'image/webp';
        ext = 'webp';
      }
      plan.supported = true;
      plan.toolId = status === '超出大小' ? 'image-compress' : 'image-convert';
      plan.targetFormat = targetFormat;
      plan.extension = ext;
      plan.quality = status === '超出大小' ? 82 : 85;
      plan.targetBytes = limitBytes;
      if (status === '超出大小') {
        plan.summary = '压缩至 ' + (item.maxMB || '') + ' MB 以内（原图保留）';
      } else {
        plan.summary = '转为 ' + ext.toUpperCase() + (limitBytes > 0 ? ' 并控制 ≤ ' + item.maxMB + ' MB' : '');
      }
      return plan;
    }

    plan.reason = '图片无法直接转换为表格或文本格式';
    return plan;
  }

  if (fileMime === 'application/pdf') {
    if (['pdf', 'any'].includes(format) && status === '超出大小') {
      plan.supported = true;
      plan.toolId = 'pdf-compress';
      plan.targetFormat = 'application/pdf';
      plan.extension = 'pdf';
      plan.quality = 80;
      plan.targetBytes = limitBytes;
      plan.summary = '图像压缩 PDF 至 ' + item.maxMB + ' MB 以内';
      return plan;
    }
    if (['image', 'jpeg', 'png', 'webp'].includes(format)) {
      plan.reason = 'PDF 转图片可能产生多页，请点「处理文件」手动选择页面';
      return plan;
    }
    plan.reason = 'PDF 无法直接转换为所要求的格式';
    return plan;
  }

  plan.reason = '当前格式暂不支持一键自动转换';
  return plan;
}
