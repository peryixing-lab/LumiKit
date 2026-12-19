import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import {
  DocumentScanner,
  DocumentScannerConfig,
  DocType,
  FilterId,
  ShootingMode,
  EditTab,
  SaveOption
} from '@kit.VisionKit';
import { LumiBackHeader } from '../../components/LumiBackHeader';
import { LumiIcon } from '../../components/LumiIcon';
import { LumiHelpNavigation } from '../help/HelpNavigation';
import { FileService, WorkspaceFile } from '../../core/FileService';
import { EcosystemBridge, LumiSharedAsset } from '../../core/EcosystemBridge';
import { isCallbackActiveForTool, LumiEcosystemCallback, parseEcosystemCallback } from '../../core/LaunchRoute';
import { lumiIncomingFiles } from '../../core/IncomingActions';
import { StorageService } from '../../core/StorageService';
import { WorkbenchStore } from '../workbench/WorkbenchStore';
import { LumiCollection } from '../workbench/WorkbenchModels';
import { LumiResultCard } from '../workbench/ResultCard';
import { FileToolRouteParam } from '../files/FileToolsPage';
import { PdfProtectRouteParam } from '../files/PdfSecurityModels';

@Builder
export function lumiDocScanBuilder() {
  LumiDocumentScanPage()
}

@Component
export struct LumiDocumentScanPage {
  @StorageProp('lumiBottomInset') bottomInset: number = 0;
  @StorageProp('lumiEcosystemCallback') rawCallback: string = '';
  @State private docScanSupported: boolean = false;
  @State private scanning: boolean = false;
  @State private filterIndex: number = 0;
  @State private autoShooting: boolean = false;
  @State private savePdfOnly: boolean = false;
  @State private insertOffset: number = 0;
  @State private shareOffset: number = 0;
  @State private importedFiles: WorkspaceFile[] = [];
  @State private library: WorkspaceFile[] = [];
  @State private collections: LumiCollection[] = [];
  @State private busy: boolean = false;
  @State private feedback: string = '';
  @State private isError: boolean = false;
  private pathStack: NavPathStack = new NavPathStack();

  private ctx(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    try {
      this.docScanSupported = canIUse('SystemCapability.AI.Component.DocScan');
    } catch (_) {
      this.docScanSupported = false;
    }
  }

  private async refreshCatalog(): Promise<void> {
    this.library = await FileService.list(this.ctx(), false);
    this.collections = await WorkbenchStore.collections();
    const importedPaths = this.importedFiles.map((entry: WorkspaceFile): string => entry.path);
    if (importedPaths.length) {
      this.importedFiles = lumiIncomingFiles(importedPaths, this.library);
      if (this.importedFiles.length !== importedPaths.length) {
        this.insertOffset = 0;
        this.shareOffset = 0;
        this.feedback = '扫描文件已变更，请核对剩余文件，分批发送将从头开始';
        this.isError = true;
      }
    }
  }

  private buildConfig(): DocumentScannerConfig {
    const config = new DocumentScannerConfig();
    config.supportType = [DocType.DOC];
    config.isGallerySupported = true;
    config.maxShotCount = 20;
    config.defaultFilterId = this.filterIndex === 1
      ? FilterId.MONOCHROME
      : this.filterIndex === 2
        ? FilterId.ORIGINAL
        : FilterId.STRENGTHEN;
    config.defaultShootingMode = this.autoShooting ? ShootingMode.AUTO : ShootingMode.MANUAL;
    config.isShareable = false;
    config.saveOptions = this.savePdfOnly ? [SaveOption.PDF] : [SaveOption.PDF, SaveOption.JPG];
    config.editTabs = [EditTab.ROTATE_TAB, EditTab.DELETE_TAB, EditTab.RESHOOT_TAB];
    return config;
  }

  private handleScanResult(code: number, _saveType: SaveOption, uris: string[]): void {
    this.scanning = false;
    if (code === -1) {
      this.feedback = '已取消扫描';
      this.isError = false;
      return;
    }
    if (code !== 200 || !uris.length) {
      this.feedback = '文档扫描未完成（状态码 ' + code.toString() + '），请重试或改用普通拍照模式';
      this.isError = true;
      return;
    }
    this.importScannedUris(uris, '文档扫描').catch((error: Error) => {
      this.feedback = error.message || '导入扫描结果失败，请重试';
      this.isError = true;
    });
  }

  private async importScannedUris(uris: string[], label: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.feedback = '正在保存扫描结果到工作区…';
    this.isError = false;
    try {
      const files = await FileService.importUris(this.ctx(), uris);
      if (!files.length) {
        this.feedback = '未获取到可导入的文件';
        this.isError = true;
        return;
      }
      for (let i = 0; i < files.length; i++) {
        files[i].role = 'final';
        await FileService.updateDetails(this.ctx(), files[i]);
      }
      await StorageService.addHistory(
        'doc-scan',
        label,
        '已保存 ' + files.length.toString() + ' 份扫描文件',
        files[0]?.path || ''
      );
      this.insertOffset = 0;
      this.shareOffset = 0;
      this.importedFiles = files;
      await this.refreshCatalog();
      if (this.importedFiles.length !== files.length) { return; }
      this.feedback = '已保存 ' + files.length.toString() + ' 份文件到工作区，可直接导出、分享或继续处理';
      this.isError = false;
    } catch (error) {
      this.feedback = (error as Error).message || '扫描文件保存失败，请重试';
      this.isError = true;
    } finally {
      this.busy = false;
    }
  }

  private async captureFallback(): Promise<void> {
    if (this.busy || this.scanning) { return; }
    try {
      const result = await cameraPicker.pick(
        this.ctx(),
        [cameraPicker.PickerMediaType.PHOTO],
        { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK }
      );
      if ((result.resultCode === undefined || result.resultCode === 0) && result.resultUri) {
        await this.importScannedUris([result.resultUri], '文档拍照');
      } else {
        this.feedback = '已取消拍照';
        this.isError = false;
      }
    } catch (error) {
      this.feedback = (error as Error).message || '拍照未完成，请重试';
      this.isError = true;
    }
  }

  private continueTo(toolId: string, filePath: string): void {
    if (toolId === 'pdf-protect') {
      const param = new PdfProtectRouteParam();
      param.filePath = filePath;
      this.pathStack.pushPathByName('pdf-protect', param);
      return;
    }
    const param = new FileToolRouteParam();
    param.toolId = toolId;
    param.filePath = filePath;
    this.pathStack.pushPathByName('fileTool', param);
  }

  private nextActions(file: WorkspaceFile): MenuElement[] {
    if (file.mime === 'application/pdf') {
      return [
        { value: '压缩 PDF', action: () => { this.continueTo('pdf-compress', file.path); } },
        { value: '水印 / 签名 / 加密', action: () => { this.continueTo('pdf-protect', file.path); } },
        { value: '整理页面', action: () => { this.continueTo('pdf-edit', file.path); } },
        { value: 'PDF 转图片', action: () => { this.continueTo('pdf-images', file.path); } }
      ];
    }
    if (file.mime.startsWith('image/')) {
      return [
        { value: '转为 PDF', action: () => { this.continueTo('images-pdf', file.path); } },
        { value: '识别文字', action: () => { this.continueTo('image-ocr', file.path); } },
        { value: '压缩图片', action: () => { this.continueTo('image-compress', file.path); } },
        { value: '图片转换', action: () => { this.continueTo('image-convert', file.path); } }
      ];
    }
    return [];
  }

  private activeCallback(): LumiEcosystemCallback | undefined {
    const cb = parseEcosystemCallback(this.rawCallback);
    return isCallbackActiveForTool(cb, 'doc-scan') ? cb : undefined;
  }

  private hasActiveCallback(): boolean {
    return this.activeCallback() !== undefined;
  }

  private callbackNoteLabel(): string {
    const cb = this.activeCallback();
    return cb && cb.noteTitle ? cb.noteTitle : '当前笔记';
  }

  private clearCallback(): void {
    AppStorage.setOrCreate('lumiEcosystemCallback', '');
  }

  private batchLabel(offset: number): string {
    if (this.importedFiles.length <= EcosystemBridge.MAX_NOTE_ASSETS) { return ''; }
    const end = Math.min(offset + EcosystemBridge.MAX_NOTE_ASSETS, this.importedFiles.length);
    return '第 ' + (offset + 1).toString() + '–' + end.toString() + ' 份 · ';
  }

  private async sendScanBatch(insert: boolean): Promise<void> {
    const cb = this.activeCallback();
    if ((insert && !cb) || this.busy || !this.importedFiles.length) { return; }
    this.busy = true;
    try {
      const offset = insert ? this.insertOffset : this.shareOffset;
      const batch = this.importedFiles.slice(offset, offset + EcosystemBridge.MAX_NOTE_ASSETS);
      if (!batch.length) { throw new Error('扫描文件已变更，请重新选择'); }
      const assets = batch.map((file: WorkspaceFile, index: number): LumiSharedAsset => {
        const asset = new LumiSharedAsset();
        asset.placeholder = 'lumikit-asset://scan-' + index.toString();
        asset.path = file.path;
        asset.fileName = file.name || '扫描件_' + (offset + index + 1).toString() + '.jpg';
        asset.mime = file.mime || FileService.mime(asset.fileName);
        return asset;
      });
      const names = assets.map((entry: LumiSharedAsset): string => entry.fileName);
      const placeholders = assets.map((entry: LumiSharedAsset): string => entry.placeholder);
      const end = offset + batch.length;
      const hasMore = end < this.importedFiles.length;
      const label = this.batchLabel(offset);
      if (insert && cb) {
        const md = EcosystemBridge.buildScanInsertMarkdown(names, placeholders);
        await EcosystemBridge.insertIntoLexiNote(this.ctx(), cb, md, 'doc-scan', '扫描文档插回知萤笔记', assets);
        this.insertOffset = hasMore ? end : 0;
        if (!hasMore) { this.clearCallback(); }
      } else {
        const title = label + (names[0] || '文档扫描归档');
        const sourceId = EcosystemBridge.workspaceSourceId(batch[0].id);
        const md = EcosystemBridge.buildScanNoteMarkdown(title, names, placeholders, '', undefined, sourceId);
        await EcosystemBridge.shareMarkdownToLexiNote(this.ctx(), title, md, 'doc-scan', '沉淀扫描件到知萤笔记', assets);
        this.shareOffset = hasMore ? end : 0;
      }
      this.feedback = label + '已发起分享，请在知萤确认' + (hasMore ? '，再返回此页继续发送下一批' : '');
      this.isError = false;
    } catch (error) {
      this.feedback = (error as Error).message || '发送扫描件到知萤失败，请重试';
      this.isError = true;
    } finally {
      this.busy = false;
    }
  }

  private handleBack(): boolean {
    if (this.scanning) {
      this.scanning = false;
      this.feedback = '已退出文档扫描';
      this.isError = false;
      return true;
    }
    if (this.busy) {
      return true;
    }
    this.pathStack.pop();
    return true;
  }

  @Builder
  private titleBar() {
    LumiBackHeader({
      title: '文档扫描',
      showTutorial: true,
      tutorialEnabled: !this.busy && !this.scanning,
      onBack: () => { this.handleBack(); },
      onTutorial: () => { LumiHelpNavigation.open(this.pathStack, 'doc-scan'); }
    })
  }

  @Builder
  private choiceButton(label: string, active: boolean, id: string, onSelect: () => void) {
    Button(label, { type: ButtonType.Normal })
      .id(id)
      .layoutWeight(1)
      .height(40)
      .fontSize(12)
      .borderRadius(12)
      .backgroundColor(active ? $r('app.color.brand') : $r('app.color.soft_surface'))
      .fontColor(active ? $r('app.color.inverse_text') : $r('app.color.text_primary'))
      .enabled(!this.busy)
      .onClick(() => { onSelect(); })
  }

  build() {
    NavDestination() {
      if (this.scanning && this.docScanSupported) {
        DocumentScanner({
          scannerConfig: this.buildConfig(),
          onResult: (code: number, saveType: SaveOption, uris: string[]): void => {
            this.handleScanResult(code, saveType, uris);
          }
        })
          .width('100%')
          .height('100%')
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      } else {
        Scroll() {
          Column({ space: 16 }) {
            if (this.hasActiveCallback()) {
              Row({ space: 10 }) {
                Column({ space: 4 }) {
                  Text('知萤联动 · 将插回《' + this.callbackNoteLabel() + '》')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.brand'))
                  Text('完成扫描后可直接插回原笔记光标处，或点下方「识别文字」后再插回。')
                    .fontSize(11)
                    .lineHeight(17)
                    .fontColor($r('app.color.text_secondary'))
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                Button('取消', { buttonStyle: ButtonStyleMode.TEXTUAL })
                  .id('doc-scan-cancel-callback')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .enabled(!this.busy)
                  .onClick(() => { this.clearCallback(); })
              }
                .padding(14)
                .width('100%')
                .backgroundColor($r('app.color.brand_soft'))
                .borderRadius(16)
            }
            Column({ space: 8 }) {
              Row({ space: 12 }) {
                Column() {
                  LumiIcon({ name: 'tool-doc-scan', iconSize: 26 })
                }
                  .width(48)
                  .height(48)
                  .justifyContent(FlexAlign.Center)
                  .borderRadius(16)
                  .backgroundColor($r('app.color.brand_soft'))
                Column({ space: 4 }) {
                  Text('纸质文档一键变清晰 PDF')
                    .fontSize(19)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                  Text('自动裁边、透视矫正与滤镜增强，也可从相册导入多页。')
                    .fontSize(12)
                    .lineHeight(19)
                    .fontColor($r('app.color.text_secondary'))
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%')
            }
              .padding(18)
              .width('100%')
              .backgroundColor($r('app.color.surface'))
              .borderRadius(20)

            if (this.docScanSupported) {
              Column({ space: 14 }) {
                Text('扫描设置')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                Text('默认滤镜')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                Row({ space: 8 }) {
                  this.choiceButton('文档增强', this.filterIndex === 0, 'scan-filter-strengthen', () => {
                    this.filterIndex = 0;
                  })
                  this.choiceButton('黑白扫描', this.filterIndex === 1, 'scan-filter-mono', () => {
                    this.filterIndex = 1;
                  })
                  this.choiceButton('保留原图', this.filterIndex === 2, 'scan-filter-original', () => {
                    this.filterIndex = 2;
                  })
                }.width('100%')

                Text('拍摄与导出格式')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                Row({ space: 8 }) {
                  this.choiceButton('手动拍摄', !this.autoShooting, 'scan-mode-manual', () => {
                    this.autoShooting = false;
                  })
                  this.choiceButton('自动识别拍摄', this.autoShooting, 'scan-mode-auto', () => {
                    this.autoShooting = true;
                  })
                }.width('100%')

                Row({ space: 8 }) {
                  this.choiceButton('允许 PDF 与图片', !this.savePdfOnly, 'scan-save-both', () => {
                    this.savePdfOnly = false;
                  })
                  this.choiceButton('仅保存为 PDF', this.savePdfOnly, 'scan-save-pdf', () => {
                    this.savePdfOnly = true;
                  })
                }.width('100%')
              }
                .padding(18)
                .width('100%')
                .backgroundColor($r('app.color.surface'))
                .borderRadius(20)

              Button(this.busy ? '正在保存…' : '开始文档扫描')
                .id('doc-scan-start')
                .width('100%')
                .height(52)
                .fontWeight(FontWeight.Bold)
                .backgroundColor($r('app.color.brand'))
                .fontColor($r('app.color.inverse_text'))
                .enabled(!this.busy)
                .onClick(() => {
                  this.feedback = '';
                  this.isError = false;
                  this.scanning = true;
                })

              Button('改用普通拍照（单张原图）', { buttonStyle: ButtonStyleMode.TEXTUAL })
                .id('doc-scan-fallback')
                .fontColor($r('app.color.brand'))
                .enabled(!this.busy)
                .onClick(() => { this.captureFallback(); })
            } else {
              Column({ space: 12 }) {
                Text('当前设备暂不支持智能文档扫描组件')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                Text('系统文档扫描需要具备 AI 文档识别能力的真机设备。仍可直接调用相机拍照，拍完后一键转为 PDF 或识别文字。')
                  .fontSize(12)
                  .lineHeight(20)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                Button(this.busy ? '正在导入…' : '调用相机拍照')
                  .id('doc-scan-fallback-camera')
                  .width('100%')
                  .height(48)
                  .backgroundColor($r('app.color.brand'))
                  .fontColor($r('app.color.inverse_text'))
                  .enabled(!this.busy)
                  .onClick(() => { this.captureFallback(); })
              }
                .padding(18)
                .width('100%')
                .backgroundColor($r('app.color.surface'))
                .borderRadius(20)
            }

            if (this.feedback) {
              Text(this.feedback)
                .id('doc-scan-feedback')
                .fontSize(13)
                .lineHeight(21)
                .fontColor(this.isError ? $r('app.color.error') : $r('app.color.success'))
                .padding(16)
                .width('100%')
                .backgroundColor($r('app.color.surface'))
                .borderRadius(14)
            }

            if (this.importedFiles.length) {
              Text('本次扫描结果')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              if (this.importedFiles.length > EcosystemBridge.MAX_NOTE_ASSETS) {
                Text('共 ' + this.importedFiles.length.toString() + ' 份文件。知萤每次最多接收 8 份，请按顺序分批发送。每批可插回原笔记或单独存为一篇笔记。')
                  .fontSize(12).lineHeight(19).width('100%').fontColor($r('app.color.text_secondary'))
              }
              if (this.hasActiveCallback()) {
                Button(this.batchLabel(this.insertOffset) + '插回知萤《' + this.callbackNoteLabel() + '》')
                  .id('doc-scan-insert-lexinote')
                  .width('100%')
                  .height(48)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .backgroundColor($r('app.color.brand'))
                  .fontColor($r('app.color.inverse_text'))
                  .enabled(!this.busy)
                  .onClick(() => { this.sendScanBatch(true); })
              }
              Button(this.batchLabel(this.shareOffset) + '保存到知萤笔记')
                .id('doc-scan-share-lexinote')
                .width('100%')
                .height(42)
                .fontSize(13)
                .backgroundColor($r('app.color.brand_soft'))
                .fontColor($r('app.color.brand'))
                .enabled(!this.busy)
                .onClick(() => { this.sendScanBatch(false); })
              ForEach(this.importedFiles, (file: WorkspaceFile) => {
                LumiResultCard({
                  file: file,
                  hasParentContext: true,
                  parentCollections: this.collections,
                  parentFiles: this.library,
                  actions: this.nextActions(file),
                  onChanged: () => { this.refreshCatalog().catch(() => {}); },
                  onContinue: (entry: WorkspaceFile) => {
                    this.continueTo(entry.mime === 'application/pdf' ? 'pdf-compress' : 'images-pdf', entry.path);
                  }
                })
              }, (file: WorkspaceFile): string => file.id + '_' + file.size.toString() + '_' + file.name)
            }
          }.width('100%').padding({ left: 22, right: 22, top: 14, bottom: 40 + this.bottomInset })
        }
          .width('100%')
          .height('100%')
          .contentStartOffset(56)
          .scrollBar(BarState.Off)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
    }
      .hideBackButton(true)
      .hideTitleBar(this.scanning && this.docScanSupported)
      .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
      .title({ builder: () => { this.titleBar(); }, height: 56 }, {
        barStyle: BarStyle.STACK,
        scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR }
      })
      .onReady((context: NavDestinationContext) => {
        this.pathStack = context.pathStack;
        this.refreshCatalog().catch(() => {});
      })
      .onShown(() => {
        if (!this.scanning) { this.refreshCatalog().catch(() => {}); }
      })
      .onBackPressed(() => { return this.handleBack(); })
      .backgroundColor($r('app.color.background'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
