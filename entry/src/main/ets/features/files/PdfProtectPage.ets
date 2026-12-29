import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { LengthMetricsUnit } from '@kit.ArkUI';
import { taskpool } from '@kit.ArkTS';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { LumiBackHeader } from '../../components/LumiBackHeader';
import { LumiIcon } from '../../components/LumiIcon';
import { LumiHelpNavigation } from '../help/HelpNavigation';
import { FileService, WorkspaceFile } from '../../core/FileService';
import { StorageService } from '../../core/StorageService';
import { TaskManager } from '../../core/TaskManager';
import { WorkbenchStore } from '../workbench/WorkbenchStore';
import { LumiCollection } from '../workbench/WorkbenchModels';
import { LumiResultCard } from '../workbench/ResultCard';
import { processFiles, ProcessingOptions } from './FileProcessor';
import { FilePreview } from './FilePreview';
import { FileToolRouteParam } from './FileToolsPage';
import {
  LumiPdfSecurityOptions,
  LUMI_WATERMARK_PRESETS,
  PdfProtectRouteParam,
  validatePdfSecurityOptions
} from './PdfSecurityModels';

export { PdfProtectRouteParam };

class LumiInkPoint {
  x: number = 0;
  y: number = 0;
}

class LumiInkStroke {
  color: string = '#1D2D43';
  points: LumiInkPoint[] = [];
}

@Builder
export function pdfProtectBuilder() {
  LumiPdfProtectPage()
}

@Component
export struct LumiPdfProtectPage {
  @StorageProp('lumiBottomInset') bottomInset: number = 0;
  @State private library: WorkspaceFile[] = [];
  @State private collections: LumiCollection[] = [];
  @State private selectedFile: WorkspaceFile | undefined = undefined;
  @State private outputs: WorkspaceFile[] = [];
  @State private showLibrary: boolean = false;
  @State private showingPreview: boolean = false;
  @State private openPassword: string = '';

  @State private watermarkText: string = '';
  @State private watermarkOpacityPct: number = 28;
  @State private watermarkRotation: number = -35;
  @State private watermarkColorIdx: number = 0;
  @State private removeOldWatermark: boolean = false;

  @State private signingPadOpen: boolean = false;
  @State private penColorIdx: number = 0;
  @State private strokeCount: number = 0;
  @State private sigPath: string = '';
  @State private sigPageText: string = '';
  @State private sigPosition: string = 'bottom-right';

  @State private securityMode: string = 'keep';
  @State private newPassword: string = '';
  @State private confirmPassword: string = '';
  @State private outputName: string = '';

  @State private busy: boolean = false;
  @State private feedback: string = '';
  @State private isError: boolean = false;

  private pathStack: NavPathStack = new NavPathStack();
  private padContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private padWidth: number = 320;
  private padHeight: number = 240;
  private strokes: LumiInkStroke[] = [];
  private activeStroke: LumiInkStroke | undefined = undefined;

  private readonly penColors: string[] = ['#1D2D43', '#234C9B', '#C44D62'];
  private readonly watermarkColorLabels: string[] = ['浅灰', '品牌蓝', '印章红'];
  private readonly watermarkColorValues: number[] = [0x808080, 0xDB6830, 0x423EC4];

  private ctx(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToDisappear(): void {
    this.removeSignatureFile();
  }

  private removeSignatureFile(): void {
    if (!this.sigPath) { return; }
    try {
      if (fs.accessSync(this.sigPath)) { fs.unlinkSync(this.sigPath); }
    } catch (_) {}
    this.sigPath = '';
  }

  private pdfFiles(): WorkspaceFile[] {
    return this.library.filter((entry: WorkspaceFile): boolean => entry.mime === 'application/pdf');
  }

  private async refreshCatalog(): Promise<void> {
    this.library = await FileService.list(this.ctx(), false);
    this.collections = await WorkbenchStore.collections();
    if (this.selectedFile) {
      const targetPath = this.selectedFile.path;
      this.selectedFile = this.library.find((entry: WorkspaceFile): boolean => entry.path === targetPath);
    }
    const outputPaths = this.outputs.map((entry: WorkspaceFile): string => entry.path);
    this.outputs = this.library.filter((entry: WorkspaceFile): boolean => outputPaths.includes(entry.path));
  }

  private async loadInitial(param?: PdfProtectRouteParam): Promise<void> {
    try {
      await this.refreshCatalog();
      if (param?.filePath) {
        const matched = this.pdfFiles().find((entry: WorkspaceFile): boolean => entry.path === param.filePath);
        if (matched) {
          this.selectedFile = matched;
        }
      }
    } catch (error) {
      this.fail(error as Error);
    }
  }

  private fail(error: Error): void {
    this.feedback = error.message || '处理未完成，请检查设置后重试';
    this.isError = true;
  }

  private async pickPdf(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      const picked = await FileService.pickFiles(this.ctx(), ['PDF|.pdf'], 1);
      await this.refreshCatalog();
      if (picked.length > 0) {
        this.selectedFile = picked[0];
        this.outputs = [];
        this.showingPreview = false;
        this.showLibrary = false;
        this.feedback = '';
      }
    } catch (error) {
      this.fail(error as Error);
    } finally {
      this.busy = false;
    }
  }

  private redrawPad(): void {
    this.padContext.clearRect(0, 0, Math.max(1, this.padWidth), Math.max(1, this.padHeight));
    for (let i = 0; i < this.strokes.length; i++) {
      const stroke = this.strokes[i];
      if (!stroke.points.length) { continue; }
      this.padContext.strokeStyle = stroke.color;
      this.padContext.fillStyle = stroke.color;
      this.padContext.lineWidth = 3;
      this.padContext.lineCap = 'round';
      this.padContext.lineJoin = 'round';
      if (stroke.points.length === 1) {
        this.padContext.beginPath();
        this.padContext.arc(stroke.points[0].x, stroke.points[0].y, 1.5, 0, Math.PI * 2);
        this.padContext.fill();
        continue;
      }
      this.padContext.beginPath();
      this.padContext.moveTo(stroke.points[0].x, stroke.points[0].y);
      for (let j = 1; j < stroke.points.length; j++) {
        this.padContext.lineTo(stroke.points[j].x, stroke.points[j].y);
      }
      this.padContext.stroke();
    }
  }

  private handlePadTouch(event: TouchEvent): void {
    if (!event.touches || !event.touches.length) { return; }
    const touch = event.touches[0];
    const pt = new LumiInkPoint();
    pt.x = Math.max(0, Math.min(this.padWidth, touch.x));
    pt.y = Math.max(0, Math.min(this.padHeight, touch.y));
    if (event.type === TouchType.Down) {
      const stroke = new LumiInkStroke();
      stroke.color = this.penColors[this.penColorIdx];
      stroke.points = [pt];
      this.strokes.push(stroke);
      this.activeStroke = stroke;
      this.strokeCount = this.strokes.length;
      this.padContext.fillStyle = stroke.color;
      this.padContext.beginPath();
      this.padContext.arc(pt.x, pt.y, 1.5, 0, Math.PI * 2);
      this.padContext.fill();
    } else if (event.type === TouchType.Move && this.activeStroke) {
      const last = this.activeStroke.points[this.activeStroke.points.length - 1];
      this.activeStroke.points.push(pt);
      this.padContext.strokeStyle = this.activeStroke.color;
      this.padContext.lineWidth = 3;
      this.padContext.lineCap = 'round';
      this.padContext.lineJoin = 'round';
      this.padContext.beginPath();
      this.padContext.moveTo(last.x, last.y);
      this.padContext.lineTo(pt.x, pt.y);
      this.padContext.stroke();
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.activeStroke = undefined;
    }
  }

  private renderSignaturePixelMap(): image.PixelMap | undefined {
    let minX = this.padWidth;
    let minY = this.padHeight;
    let maxX = 0;
    let maxY = 0;
    for (let i = 0; i < this.strokes.length; i++) {
      for (let j = 0; j < this.strokes[i].points.length; j++) {
        const pt = this.strokes[i].points[j];
        if (pt.x < minX) { minX = pt.x; }
        if (pt.y < minY) { minY = pt.y; }
        if (pt.x > maxX) { maxX = pt.x; }
        if (pt.y > maxY) { maxY = pt.y; }
      }
    }
    const margin = 12;
    const left = Math.max(0, minX - margin);
    const top = Math.max(0, minY - margin);
    const right = Math.min(this.padWidth, maxX + margin);
    const bottom = Math.min(this.padHeight, maxY + margin);
    const cropW = Math.max(40, right - left);
    const cropH = Math.max(24, bottom - top);
    const scale = 2;
    const outW = Math.max(80, Math.round(cropW * scale));
    const outH = Math.max(48, Math.round(cropH * scale));
    let rendered: image.PixelMap | undefined = undefined;
    this.getUIContext().runScopedTask(() => {
      const offscreen = new OffscreenCanvas(outW, outH, LengthMetricsUnit.PX);
      const canvas = offscreen.getContext('2d', new RenderingContextSettings(true));
      for (let i = 0; i < this.strokes.length; i++) {
        const stroke = this.strokes[i];
        if (!stroke.points.length) { continue; }
        canvas.strokeStyle = stroke.color;
        canvas.fillStyle = stroke.color;
        canvas.lineWidth = 3 * scale;
        canvas.lineCap = 'round';
        canvas.lineJoin = 'round';
        if (stroke.points.length === 1) {
          canvas.beginPath();
          canvas.arc((stroke.points[0].x - left) * scale, (stroke.points[0].y - top) * scale, 1.5 * scale, 0, Math.PI * 2);
          canvas.fill();
          continue;
        }
        canvas.beginPath();
        canvas.moveTo((stroke.points[0].x - left) * scale, (stroke.points[0].y - top) * scale);
        for (let j = 1; j < stroke.points.length; j++) {
          canvas.lineTo((stroke.points[j].x - left) * scale, (stroke.points[j].y - top) * scale);
        }
        canvas.stroke();
      }
      rendered = canvas.getPixelMap(0, 0, outW, outH);
    });
    return rendered;
  }

  private async confirmSignature(): Promise<void> {
    if (!this.strokes.length) {
      this.fail(new Error('请先在画板区域内手写签名'));
      return;
    }
    this.busy = true;
    let pixel: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    try {
      pixel = this.renderSignaturePixelMap();
      if (!pixel) { throw new Error('签名生成失败，请重绘后重试'); }
      packer = image.createImagePacker();
      const bytes = await packer.packToData(pixel, {
        format: 'image/png',
        quality: 100,
        bufferSize: 25 * 1024 * 1024
      });
      const target = this.ctx().cacheDir + '/lumi_sig_' + Date.now().toString() + '.png';
      const file: fs.File = await fs.open(target, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try { await fs.write(file.fd, bytes); } finally { await fs.close(file); }
      this.removeSignatureFile();
      this.sigPath = target;
      this.signingPadOpen = false;
      this.feedback = '手写签名已就绪，点击「开始处理」写入 PDF';
      this.isError = false;
    } catch (error) {
      this.fail(error as Error);
    } finally {
      if (pixel) { try { await pixel.release(); } catch (_) {} }
      if (packer) { try { await packer.release(); } catch (_) {} }
      this.busy = false;
    }
  }

  private resolveSystemFont(): string[] {
    const ui = this.getUIContext();
    const candidates: string[] = ['HarmonyOS Sans SC', 'HarmonyOS_Sans_SC', 'Noto Sans CJK SC', 'HarmonyOS Sans'];
    for (let i = 0; i < candidates.length; i++) {
      const font = ui.getFont().getFontByName(candidates[i]);
      if (font && font.path) {
        return [font.path, font.postScriptName || candidates[i]];
      }
    }
    return ['', ''];
  }

  private defaultOutputBase(): string {
    if (!this.selectedFile) { return '受保护文档'; }
    const stem = this.selectedFile.name.replace(/\.pdf$/i, '').trim() || '文档';
    return stem + '_安全处理';
  }

  private async run(): Promise<void> {
    if (this.busy) { return; }
    if (!this.selectedFile) {
      this.fail(new Error('请先选择一份 PDF 文档'));
      return;
    }
    if (!canIUse('SystemCapability.OfficeService.PDFService.Core')) {
      this.fail(new Error('当前设备不支持 PDF 服务，请使用支持 PDF Kit 的设备'));
      return;
    }
    if (this.securityMode === 'encrypt' && this.newPassword !== this.confirmPassword) {
      this.fail(new Error('两次输入的新密码不一致，请核对后重试'));
      return;
    }
    const pageText = this.sigPageText.trim();
    if (pageText && (!/^\d+$/.test(pageText) || Number(pageText) < 1)) {
      this.fail(new Error('签名页码需为大于等于 1 的整数，留空表示末页'));
      return;
    }
    const sec = new LumiPdfSecurityOptions();
    sec.watermarkText = this.watermarkText.trim();
    sec.watermarkOpacity = Math.round(this.watermarkOpacityPct) / 100;
    sec.watermarkRotation = this.watermarkRotation;
    sec.watermarkSize = 28;
    sec.watermarkColorBgr = this.watermarkColorValues[this.watermarkColorIdx];
    sec.removeWatermark = this.removeOldWatermark;
    sec.signatureImagePath = this.sigPath;
    sec.signaturePage = pageText ? Number(pageText) : 0;
    sec.signaturePosition = this.sigPosition;
    sec.signatureScale = 0.24;
    sec.securityMode = this.securityMode;
    sec.newPassword = this.newPassword;
    const fontPair = this.resolveSystemFont();
    sec.fontPath = fontPair[0];
    sec.fontName = fontPair[1];

    try {
      validatePdfSecurityOptions(sec);
      FileService.assertOwned(this.ctx(), this.selectedFile.path);
    } catch (error) {
      this.fail(error as Error);
      return;
    }

    const sourceFile = this.selectedFile;
    const rawName = this.outputName.trim().replace(/\.pdf$/i, '').trim();
    const outFileName = FileService.cleanName((rawName || this.defaultOutputBase()).slice(0, 96) + '.pdf');
    const outPath = FileService.outputPath(this.ctx(), outFileName);
    const options: ProcessingOptions = {
      tool: 'pdf-protect',
      inputs: [sourceFile.path],
      outputs: [outPath],
      pages: '',
      quality: 90,
      width: 0,
      format: 'application/pdf',
      password: this.openPassword,
      security: sec
    };

    this.busy = true;
    this.feedback = '正在处理 PDF 安全与签署，请稍候…';
    this.isError = false;
    this.outputs = [];
    let recordId = '';
    try {
      recordId = await TaskManager.begin('pdf-protect', 'PDF 安全与签署', [sourceFile.path]);
      await TaskManager.running(recordId);
      const task = new taskpool.Task(processFiles, options);
      task.onReceiveData((progress: number) => { TaskManager.progress(recordId, progress).catch(() => {}); });
      const results = await taskpool.execute(task) as string[];
      const registered = await FileService.register(this.ctx(), results[0], outFileName);
      registered.role = 'final';
      registered.sourcePaths = [sourceFile.path];
      await FileService.updateDetails(this.ctx(), registered);
      await TaskManager.complete(recordId, results);
      await StorageService.addHistory('pdf-protect', 'PDF 安全与签署', '已输出 ' + registered.name, registered.path);
      this.outputs = [registered];
      await this.refreshCatalog();
      this.feedback = this.securityMode === 'encrypt'
        ? '处理完成 · 已保存加密副本（请使用支持 AES-256 的 PDF 阅读器打开）；原件已保留。'
        : '处理完成 · 副本已保存到工作区，原件已保留。';
      this.isError = false;
    } catch (error) {
      this.fail(error as Error);
      if (recordId) {
        try { await TaskManager.fail(recordId, this.feedback); } catch (_) {}
      }
    } finally {
      this.busy = false;
    }
  }

  private continueTo(toolId: string, file: WorkspaceFile): void {
    const param = new FileToolRouteParam();
    param.toolId = toolId;
    param.filePath = file.path;
    this.pathStack.pushPathByName('fileTool', param);
  }

  private nextActions(file: WorkspaceFile): MenuElement[] {
    return [
      { value: '压缩 PDF', action: () => { this.continueTo('pdf-compress', file); } },
      { value: '整理页面', action: () => { this.continueTo('pdf-edit', file); } },
      { value: 'PDF 转图片', action: () => { this.continueTo('pdf-images', file); } }
    ];
  }

  private handleBack(): boolean {
    if (this.signingPadOpen) {
      this.signingPadOpen = false;
      return true;
    }
    if (this.busy) {
      this.getUIContext().getPromptAction().showToast({ message: '正在处理 PDF，请稍候' });
      return true;
    }
    this.pathStack.pop();
    return true;
  }

  @Builder
  private titleBar() {
    LumiBackHeader({
      title: this.signingPadOpen ? '手写签名' : 'PDF 安全与签署',
      showTutorial: !this.signingPadOpen,
      tutorialEnabled: !this.busy,
      onBack: () => { this.handleBack(); },
      onTutorial: () => { LumiHelpNavigation.open(this.pathStack, 'pdf-protect'); }
    })
  }

  @Builder
  private chip(label: string, active: boolean, id: string, onSelect: () => void) {
    Button(label, { type: ButtonType.Normal })
      .id(id)
      .height(38)
      .padding({ left: 12, right: 12 })
      .fontSize(12)
      .borderRadius(12)
      .backgroundColor(active ? $r('app.color.brand') : $r('app.color.soft_surface'))
      .fontColor(active ? $r('app.color.inverse_text') : $r('app.color.text_primary'))
      .enabled(!this.busy)
      .onClick(() => { onSelect(); })
  }

  build() {
    NavDestination() {
      if (this.signingPadOpen) {
        Column({ space: 16 }) {
          Text('请在下方区域手写你的签名')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('导出时将自动裁边并生成透明背景图片，贴合 PDF 原文。')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          Row({ space: 8 }) {
            Text('笔迹颜色').fontSize(12).fontColor($r('app.color.text_secondary'))
            this.chip('墨黑', this.penColorIdx === 0, 'sig-color-0', () => { this.penColorIdx = 0; })
            this.chip('深蓝', this.penColorIdx === 1, 'sig-color-1', () => { this.penColorIdx = 1; })
            this.chip('印章红', this.penColorIdx === 2, 'sig-color-2', () => { this.penColorIdx = 2; })
          }.width('100%')

          Stack({ alignContent: Alignment.Center }) {
            if (this.strokeCount === 0) {
              Text('在此区域书写签名')
                .fontSize(16)
                .fontColor($r('app.color.text_secondary'))
            }
            Canvas(this.padContext)
              .width('100%')
              .height(260)
              .backgroundColor(Color.Transparent)
              .onReady(() => { this.redrawPad(); })
              .onAreaChange((_oldArea: Area, newArea: Area) => {
                this.padWidth = Number(newArea.width) || 320;
                this.padHeight = Number(newArea.height) || 260;
              })
              .onTouch((event: TouchEvent) => { this.handlePadTouch(event); })
          }
            .width('100%')
            .height(260)
            .backgroundColor('#FFFFFF')
            .borderRadius(20)
            .border({ width: 1, color: $r('app.color.divider') })

          Row({ space: 10 }) {
            Button('撤销一笔')
              .id('sig-undo')
              .layoutWeight(1)
              .height(44)
              .backgroundColor($r('app.color.surface'))
              .fontColor($r('app.color.text_primary'))
              .enabled(this.strokeCount > 0 && !this.busy)
              .onClick(() => {
                if (this.strokes.length) {
                  this.strokes.pop();
                  this.strokeCount = this.strokes.length;
                  this.redrawPad();
                }
              })
            Button('清空重写')
              .id('sig-clear')
              .layoutWeight(1)
              .height(44)
              .backgroundColor($r('app.color.surface'))
              .fontColor($r('app.color.error'))
              .enabled(this.strokeCount > 0 && !this.busy)
              .onClick(() => {
                this.strokes = [];
                this.strokeCount = 0;
                this.redrawPad();
              })
          }.width('100%')

          Row({ space: 10 }) {
            Button('取消')
              .id('sig-cancel')
              .layoutWeight(1)
              .height(48)
              .backgroundColor($r('app.color.soft_surface'))
              .fontColor($r('app.color.text_primary'))
              .enabled(!this.busy)
              .onClick(() => { this.signingPadOpen = false; })
            Button(this.busy ? '生成中…' : '使用此签名')
              .id('sig-confirm')
              .layoutWeight(1.5)
              .height(48)
              .fontWeight(FontWeight.Bold)
              .backgroundColor($r('app.color.brand'))
              .fontColor($r('app.color.inverse_text'))
              .enabled(!this.busy)
              .onClick(() => { this.confirmSignature(); })
          }.width('100%')
        }
          .width('100%')
          .height('100%')
          .padding({ left: 22, right: 22, top: 74, bottom: 28 + this.bottomInset })
      } else {
        Scroll() {
          Column({ space: 16 }) {
            Column({ space: 12 }) {
              Text('1. 选择 PDF 文档')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Row({ space: 10 }) {
                Button('＋ 选择 PDF')
                  .id('pdf-protect-pick')
                  .layoutWeight(1)
                  .height(46)
                  .backgroundColor($r('app.color.brand'))
                  .fontColor($r('app.color.inverse_text'))
                  .enabled(!this.busy)
                  .onClick(() => { this.pickPdf(); })
                Button('从工作区选择')
                  .id('pdf-protect-library')
                  .layoutWeight(1)
                  .height(46)
                  .backgroundColor($r('app.color.soft_surface'))
                  .fontColor($r('app.color.brand'))
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.showLibrary = !this.showLibrary;
                    this.refreshCatalog().catch(() => {});
                  })
              }.width('100%')

              if (this.showLibrary) {
                Column({ space: 8 }) {
                  if (!this.pdfFiles().length) {
                    Text('工作区暂无 PDF 文件')
                      .fontSize(12)
                      .fontColor($r('app.color.text_secondary'))
                      .padding(12)
                  }
                  ForEach(this.pdfFiles().slice(0, 20), (file: WorkspaceFile) => {
                    Button(file.name + ' · ' + FileService.sizeLabel(file.size))
                      .width('100%')
                      .fontSize(13)
                      .fontColor($r('app.color.text_primary'))
                      .backgroundColor($r('app.color.soft_surface'))
                      .enabled(!this.busy)
                      .onClick(() => {
                        this.selectedFile = file;
                        this.showLibrary = false;
                        this.outputs = [];
                        this.showingPreview = false;
                      })
                  }, (file: WorkspaceFile): string => file.id)
                }.width('100%')
              }

              if (this.selectedFile) {
                Row({ space: 10 }) {
                  LumiIcon({ name: 'tool-pdf-protect', iconSize: 22 })
                  Column({ space: 2 }) {
                    Text(this.selectedFile.name)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(2)
                    Text(FileService.sizeLabel(this.selectedFile.size))
                      .fontSize(11)
                      .fontColor($r('app.color.text_secondary'))
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  Button(this.showingPreview ? '收起预览' : '预览', { buttonStyle: ButtonStyleMode.TEXTUAL })
                    .fontSize(12)
                    .enabled(!this.busy)
                    .onClick(() => { this.showingPreview = !this.showingPreview; })
                }.width('100%').padding(12).backgroundColor($r('app.color.soft_surface')).borderRadius(14)

                if (this.showingPreview) {
                  FilePreview({ filePath: this.selectedFile.path, password: this.openPassword })
                }
              }

              TextInput({ text: this.openPassword, placeholder: '若原 PDF 已加密，请先填写原打开密码' })
                .id('pdf-protect-open-password')
                .type(InputType.Password)
                .fontSize(13)
                .backgroundColor($r('app.color.soft_surface'))
                .enabled(!this.busy)
                .onChange((text: string) => { this.openPassword = text; })
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            Column({ space: 12 }) {
              Text('2. 文字水印（可选）')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              TextInput({ text: this.watermarkText, placeholder: '输入水印文字（留空不添加），例如：仅供办理业务使用' })
                .id('pdf-protect-watermark')
                .maxLength(80)
                .backgroundColor($r('app.color.soft_surface'))
                .enabled(!this.busy)
                .onChange((text: string) => { this.watermarkText = text; })

              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(LUMI_WATERMARK_PRESETS, (preset: string, index: number) => {
                  Button(preset, { type: ButtonType.Normal })
                    .id('watermark-preset-' + index.toString())
                    .height(34)
                    .fontSize(11)
                    .padding({ left: 10, right: 10 })
                    .margin({ right: 8, bottom: 6 })
                    .borderRadius(10)
                    .backgroundColor(this.watermarkText === preset ? $r('app.color.brand_soft') : $r('app.color.soft_surface'))
                    .fontColor(this.watermarkText === preset ? $r('app.color.brand') : $r('app.color.text_secondary'))
                    .enabled(!this.busy)
                    .onClick(() => { this.watermarkText = preset; })
                }, (preset: string): string => preset)
              }.width('100%')

              Row({ space: 8 }) {
                Text('颜色').fontSize(12).fontColor($r('app.color.text_secondary'))
                ForEach(this.watermarkColorLabels, (label: string, idx: number) => {
                  this.chip(label, this.watermarkColorIdx === idx, 'wm-color-' + idx.toString(), () => {
                    this.watermarkColorIdx = idx;
                  })
                }, (label: string, idx: number): string => label + idx.toString())
              }.width('100%')

              Row({ space: 8 }) {
                Text('角度').fontSize(12).fontColor($r('app.color.text_secondary'))
                this.chip('左斜 -35°', this.watermarkRotation === -35, 'wm-angle-neg', () => {
                  this.watermarkRotation = -35;
                })
                this.chip('水平 0°', this.watermarkRotation === 0, 'wm-angle-zero', () => {
                  this.watermarkRotation = 0;
                })
                this.chip('右斜 35°', this.watermarkRotation === 35, 'wm-angle-pos', () => {
                  this.watermarkRotation = 35;
                })
              }.width('100%')

              Text('透明度  ' + Math.round(this.watermarkOpacityPct).toString() + '%')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              Slider({ value: this.watermarkOpacityPct, min: 10, max: 80, step: 2 })
                .selectedColor($r('app.color.brand'))
                .enabled(!this.busy)
                .onChange((value: number) => { this.watermarkOpacityPct = value; })
                .width('100%')

              Row({ space: 10 }) {
                Text('先移除文档已有水印')
                  .fontSize(13)
                  .fontColor($r('app.color.text_primary'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.removeOldWatermark })
                  .enabled(!this.busy)
                  .onChange((isOn: boolean) => { this.removeOldWatermark = isOn; })
              }.width('100%')
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            Column({ space: 12 }) {
              Text('3. 手写签名（可选）')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Row({ space: 10 }) {
                Button(this.sigPath ? '重新绘制签名' : '打开手写签名板')
                  .id('pdf-protect-sign-open')
                  .layoutWeight(1)
                  .height(44)
                  .backgroundColor($r('app.color.brand_soft'))
                  .fontColor($r('app.color.brand'))
                  .enabled(!this.busy)
                  .onClick(() => { this.signingPadOpen = true; })
                if (this.sigPath) {
                  Button('清除签名')
                    .id('pdf-protect-sign-clear')
                    .height(44)
                    .backgroundColor($r('app.color.soft_surface'))
                    .fontColor($r('app.color.error'))
                    .enabled(!this.busy)
                    .onClick(() => {
                      this.removeSignatureFile();
                      this.strokes = [];
                      this.strokeCount = 0;
                    })
                }
              }.width('100%')

              if (this.sigPath) {
                Row({ space: 12 }) {
                  Image(fileUri.getUriFromPath(this.sigPath))
                    .width(120)
                    .height(54)
                    .objectFit(ImageFit.Contain)
                    .backgroundColor('#FFFFFF')
                    .borderRadius(10)
                    .border({ width: 1, color: $r('app.color.divider') })
                  Text('已采集手写签名，将保持透明背景写入页面。')
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                    .layoutWeight(1)
                }.width('100%')

                TextInput({ text: this.sigPageText, placeholder: '写入第几页（整数，留空默认最后一页）' })
                  .id('pdf-protect-sign-page')
                  .type(InputType.Number)
                  .backgroundColor($r('app.color.soft_surface'))
                  .enabled(!this.busy)
                  .onChange((text: string) => { this.sigPageText = text; })

                Row({ space: 8 }) {
                  Text('位置').fontSize(12).fontColor($r('app.color.text_secondary'))
                  this.chip('左下角', this.sigPosition === 'bottom-left', 'sig-pos-left', () => {
                    this.sigPosition = 'bottom-left';
                  })
                  this.chip('底部居中', this.sigPosition === 'bottom-center', 'sig-pos-center', () => {
                    this.sigPosition = 'bottom-center';
                  })
                  this.chip('右下角', this.sigPosition === 'bottom-right', 'sig-pos-right', () => {
                    this.sigPosition = 'bottom-right';
                  })
                }.width('100%')
              }
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            Column({ space: 12 }) {
              Text('4. 密码保护（可选）')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Row({ space: 8 }) {
                this.chip('保持不变', this.securityMode === 'keep', 'sec-mode-keep', () => {
                  this.securityMode = 'keep';
                })
                this.chip('设置打开密码', this.securityMode === 'encrypt', 'sec-mode-encrypt', () => {
                  this.securityMode = 'encrypt';
                })
                this.chip('移除打开密码', this.securityMode === 'decrypt', 'sec-mode-decrypt', () => {
                  this.securityMode = 'decrypt';
                })
              }.width('100%')

              if (this.securityMode === 'encrypt') {
                TextInput({ text: this.newPassword, placeholder: '新密码（1–64 位英文、数字及符号）' })
                  .id('pdf-protect-new-password')
                  .type(InputType.Password)
                  .maxLength(64)
                  .backgroundColor($r('app.color.soft_surface'))
                  .enabled(!this.busy)
                  .onChange((text: string) => { this.newPassword = text; })
                TextInput({ text: this.confirmPassword, placeholder: '再次输入新密码确认' })
                  .id('pdf-protect-confirm-password')
                  .type(InputType.Password)
                  .maxLength(64)
                  .backgroundColor($r('app.color.soft_surface'))
                  .enabled(!this.busy)
                  .onChange((text: string) => { this.confirmPassword = text; })
                Text('采用 AES-256 加密，需在支持 AES-256 的 PDF 阅读器中打开；仅支持 ASCII 字符。')
                  .fontSize(11)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
              } else if (this.securityMode === 'decrypt') {
                Text('将使用上方填写的原密码打开文档，并生成一份无密码副本；原文件保留。')
                  .fontSize(11)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
              }
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            Column({ space: 8 }) {
              Text('输出文件名')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              TextInput({ text: this.outputName, placeholder: '留空自动命名为“' + this.defaultOutputBase() + '.pdf”' })
                .id('pdf-protect-output-name')
                .maxLength(96)
                .backgroundColor($r('app.color.soft_surface'))
                .enabled(!this.busy)
                .onChange((text: string) => { this.outputName = text; })
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            Button(this.busy ? '正在生成安全副本…' : '开始处理')
              .id('pdf-protect-run')
              .width('100%')
              .height(52)
              .fontWeight(FontWeight.Bold)
              .backgroundColor($r('app.color.brand'))
              .fontColor($r('app.color.inverse_text'))
              .enabled(!this.busy)
              .onClick(() => { this.run(); })

            if (this.feedback) {
              Text(this.feedback)
                .id('pdf-protect-feedback')
                .fontSize(13)
                .lineHeight(21)
                .fontColor(this.isError ? $r('app.color.error') : $r('app.color.success'))
                .padding(16)
                .width('100%')
                .backgroundColor($r('app.color.surface'))
                .borderRadius(14)
            }

            ForEach(this.outputs, (file: WorkspaceFile) => {
              LumiResultCard({
                file: file,
                hasParentContext: true,
                parentCollections: this.collections,
                parentFiles: this.library,
                actions: this.nextActions(file),
                onChanged: () => { this.refreshCatalog().catch(() => {}); },
                onContinue: (entry: WorkspaceFile) => { this.continueTo('pdf-compress', entry); }
              })
            }, (file: WorkspaceFile): string => file.id + '_' + file.size.toString() + '_' + file.name)
          }.width('100%').padding({ left: 22, right: 22, top: 14, bottom: 44 + this.bottomInset })
        }
          .width('100%')
          .height('100%')
          .contentStartOffset(56)
          .scrollBar(BarState.Off)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
    }
      .hideBackButton(true)
      .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
      .title({ builder: () => { this.titleBar(); }, height: 56 }, {
        barStyle: BarStyle.STACK,
        scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR }
      })
      .onReady((context: NavDestinationContext) => {
        this.pathStack = context.pathStack;
        this.loadInitial(context.pathInfo.param as PdfProtectRouteParam);
      })
      .onBackPressed(() => { return this.handleBack(); })
      .backgroundColor($r('app.color.background'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
