import { BusinessError } from '@kit.BasicServicesKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';

export class OcrService {
  private static queue: Promise<void> = Promise.resolve();

  static async recognize(path: string): Promise<string> {
    const previous = OcrService.queue;
    let releaseQueue: () => void = () => {};
    OcrService.queue = new Promise<void>((resolve: () => void) => { releaseQueue = resolve; });
    await previous;
    try {
      return await OcrService.runRecognize(path);
    } finally {
      releaseQueue();
    }
  }

  private static async runRecognize(path: string): Promise<string> {
    if (!canIUse('SystemCapability.AI.OCR.TextRecognition')) { throw new Error('当前设备不支持系统文字识别'); }
    const source = image.createImageSource(path);
    if (!source) { throw new Error('无法读取图片，请确认文件完整且格式受支持'); }
    let initialized = false;
    try {
      const info = await source.getImageInfo();
      if (info.size.width <= 0 || info.size.height <= 0) { throw new Error('图片尺寸无效'); }
      if (info.size.width * info.size.height > 40000000) { throw new Error('图片过大，请先缩小'); }
      if (!await textRecognition.init()) { throw new Error('系统文字识别服务暂不可用，请在支持此能力的真机上重试'); }
      initialized = true;
      const ratio = Math.min(1, 4096 / Math.max(info.size.width, info.size.height));
      const pixel = await source.createPixelMap({ desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        desiredSize: { width: Math.max(1, Math.round(info.size.width * ratio)), height: Math.max(1, Math.round(info.size.height * ratio)) } });
      try {
        const result = await textRecognition.recognizeText({ pixelMap: pixel });
        if (!result.value.trim()) { throw new Error('未识别到文字，请选择更清晰的图片'); }
        return result.value;
      } finally { try { await pixel.release(); } catch (_) {} }
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code === 1001400001 || code === 1001400002) { throw new Error('系统文字识别服务异常（' + code.toString() + '），请换一张清晰图片或在真机上重试'); }
      if (code === 200 || (error as Error).message?.toLowerCase().includes('timed out')) {
        throw new Error('系统文字识别服务超时，请稍后重试或在支持此能力的真机上使用');
      }
      throw new Error((error as Error).message || '文字识别未完成');
    } finally {
      try { await source.release(); } catch (_) {}
      if (initialized) { try { await textRecognition.release(); } catch (_) {} }
    }
  }
}
