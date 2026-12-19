export class PdfProtectRouteParam {
  filePath: string = '';
}

export class LumiPdfSecurityOptions {
  watermarkText: string = '';
  watermarkOpacity: number = 0.28;
  watermarkRotation: number = -35;
  watermarkSize: number = 28;
  watermarkColorBgr: number = 0x808080;
  removeWatermark: boolean = false;
  signatureImagePath: string = '';
  signaturePage: number = 0;
  signaturePosition: string = 'bottom-right';
  signatureScale: number = 0.24;
  securityMode: string = 'keep';
  newPassword: string = '';
  fontPath: string = '';
  fontName: string = '';
}

export class LumiSignatureRect {
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
}

export const LUMI_WATERMARK_PRESETS: string[] = [
  '仅供办理业务使用，复印无效',
  '内部资料 · 请勿外传',
  '个人证件 · 他用无效'
];

export function validatePdfSecurityOptions(options: LumiPdfSecurityOptions): void {
  if (!options) {
    throw new Error('请至少选择一项安全或签署操作（水印、签名或密码）');
  }
  const hasWatermark = typeof options.watermarkText === 'string' && options.watermarkText.trim().length > 0;
  const hasRemoveWatermark = options.removeWatermark === true;
  const hasSignature = typeof options.signatureImagePath === 'string' && options.signatureImagePath.trim().length > 0;
  const mode = options.securityMode || 'keep';
  if (!['keep', 'encrypt', 'decrypt'].includes(mode)) {
    throw new Error('不支持的 PDF 安全模式');
  }
  if (!hasWatermark && !hasRemoveWatermark && !hasSignature && mode === 'keep') {
    throw new Error('请至少选择一项安全或签署操作（水印、签名或密码）');
  }
  if (hasWatermark) {
    if (options.watermarkText.trim().length > 80) {
      throw new Error('水印文字最多 80 个字符');
    }
    if (!Number.isFinite(options.watermarkOpacity) || options.watermarkOpacity < 0.08 || options.watermarkOpacity > 0.85) {
      throw new Error('水印透明度需在 8% 至 85% 之间');
    }
    if (!Number.isFinite(options.watermarkRotation) || options.watermarkRotation < -90 || options.watermarkRotation > 90) {
      throw new Error('水印旋转角度需在 -90° 至 90° 之间');
    }
    if (!Number.isFinite(options.watermarkSize) || options.watermarkSize < 12 || options.watermarkSize > 72) {
      throw new Error('水印字号需在 12 至 72 之间');
    }
  }
  if (hasSignature) {
    if (!Number.isInteger(options.signaturePage) || options.signaturePage < 0) {
      throw new Error('签名页码需为大于或等于 1 的整数，留空表示末页');
    }
    if (!['bottom-right', 'bottom-center', 'bottom-left'].includes(options.signaturePosition)) {
      throw new Error('不支持的签名位置');
    }
    if (!Number.isFinite(options.signatureScale) || options.signatureScale < 0.12 || options.signatureScale > 0.45) {
      throw new Error('签名比例需在 12% 至 45% 之间');
    }
  }
  if (mode === 'encrypt') {
    if (typeof options.newPassword !== 'string' || !/^[\x20-\x7E]{1,64}$/.test(options.newPassword)) {
      throw new Error('PDF 密码仅支持 1–64 位英文、数字及常见符号（ASCII 字符）');
    }
  }
}

export function computeSignaturePlacement(
  pageWidth: number,
  pageHeight: number,
  imgWidth: number,
  imgHeight: number,
  position: string,
  widthFraction: number
): LumiSignatureRect {
  const safePageW = Math.max(1, pageWidth);
  const safePageH = Math.max(1, pageHeight);
  const safeImgW = Math.max(1, imgWidth);
  const safeImgH = Math.max(1, imgHeight);
  const margin = Math.min(36, safePageW * 0.08, safePageH * 0.08);
  const maxW = Math.max(1, safePageW - margin * 2);
  const maxH = Math.max(1, safePageH * 0.35);
  let width = Math.min(maxW, Math.max(Math.min(24, maxW), safePageW * widthFraction));
  let height = width * safeImgH / safeImgW;
  if (height > maxH) {
    height = maxH;
    width = Math.min(maxW, height * safeImgW / safeImgH);
  }
  const y = Math.max(0, Math.min(safePageH - height, margin));
  let x = safePageW - margin - width;
  if (position === 'bottom-left') {
    x = margin;
  } else if (position === 'bottom-center') {
    x = (safePageW - width) / 2;
  }
  x = Math.max(0, Math.min(safePageW - width, x));
  const rect = new LumiSignatureRect();
  rect.x = x;
  rect.y = y;
  rect.width = width;
  rect.height = height;
  return rect;
}
