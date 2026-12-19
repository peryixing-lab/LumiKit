import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { deviceInfo } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { StorageService } from '../core/StorageService';
import { FileService, WorkspaceFile } from '../core/FileService';
import {
  buildEcosystemCallback,
  extractIncomingFileUris,
  resolveLaunchRoute,
  serializeEcosystemCallback
} from '../core/LaunchRoute';
import { hiAppEvent, hilog } from '@kit.PerformanceAnalysisKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined;
  private avoidListening: boolean = false;
  private windowStatusListening: boolean = false;
  private windowFocusListening: boolean = false;
  private readonly avoidListener: (options: window.AvoidAreaOptions) => void = (_options: window.AvoidAreaOptions): void => {
    this.updateInsets();
  };
  private readonly windowStatusListener: (status: window.WindowStatusType) => void = (status: window.WindowStatusType): void => {
    this.updateWindowStatus(status);
  };
  private readonly windowFocusListener: (state: window.WindowFocusState) => void = (state: window.WindowFocusState): void => {
    AppStorage.setOrCreate('lumiWindowFocused', state.isFocused);
  };

  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.receiveShare(_want);
    this.registerExternalLogManager();
    this.applySavedColorMode().catch(() => {});
  }

  private modernApi(): boolean {
    try { return deviceInfo.apiAvailable('26.0.1'); } catch (_) { return false; }
  }

  /** Keeps the fault-log sandbox below its quota by deleting the oldest external logs first. */
  private registerExternalLogManager(): void {
    if (!this.modernApi()) { return; }
    try {
      if (hiAppEvent.isExternalLogManagerRegistered()) { return; }
      const manager: hiAppEvent.ExternalLogManager = {
        onCapacityReached: (container: hiAppEvent.ExternalLogContainer): void => {
          try {
            const logs: hiAppEvent.ExternalLogWrapper[] = Array.from(container.getAllLogs());
            logs.sort((left: hiAppEvent.ExternalLogWrapper, right: hiAppEvent.ExternalLogWrapper): number =>
              left.getGenerationTime() - right.getGenerationTime());
            let totalKb = logs.reduce((sum: number, entry: hiAppEvent.ExternalLogWrapper): number =>
              sum + entry.getSizeInKb(), 0);
            let removed = 0;
            for (const entry of logs) {
              if (totalKb <= 3 * 1024) { break; }
              try {
                fs.unlinkSync(entry.getFilePath());
                totalKb -= entry.getSizeInKb();
                removed++;
              } catch (_) {}
            }
            hilog.info(0x1040, 'LumiKit', 'External log quota cleaned: %{public}d files', removed);
          } catch (error) {
            hilog.warn(0x1040, 'LumiKit', 'External log cleanup failed: %{public}s', (error as Error).message);
          }
        }
      };
      hiAppEvent.registerExternalLogManager(manager);
    } catch (error) {
      hilog.warn(0x1040, 'LumiKit', 'External log manager unavailable: %{public}s', (error as Error).message);
    }
  }

  private async applySavedColorMode(): Promise<void> {
    try {
      const settings = await preferences.getPreferences(this.context, 'lumikit_settings');
      const theme = await settings.get('theme', 'system') as string;
      const mode = theme === 'dark'
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : theme === 'light'
          ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
          : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      this.context.getApplicationContext().setColorMode(mode);
    } catch {
      try {
        this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      } catch {}
    }
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void { this.receiveShare(want); }

  private async receiveShare(want: Want): Promise<void> {
    const rawUri = typeof want.uri === 'string' ? want.uri.trim() : '';
    const directToolId = typeof want.parameters?.['lumiToolId'] === 'string' ? want.parameters['lumiToolId'] as string : '';
    const directItemId = typeof want.parameters?.['lumiItemId'] === 'string' ? want.parameters['lumiItemId'] as string : '';
    const cardParamsRaw = want.parameters?.['params'];
    const cardParamsJson = typeof cardParamsRaw === 'string' ? cardParamsRaw : '';
    const launched = resolveLaunchRoute(rawUri, directToolId, directItemId, cardParamsJson);
    const paramCallbackApp = typeof want.parameters?.['lumiCallbackApp'] === 'string' ? want.parameters['lumiCallbackApp'] as string : '';
    const paramCallbackAction = typeof want.parameters?.['lumiCallbackAction'] === 'string' ? want.parameters['lumiCallbackAction'] as string : '';
    const paramNoteId = typeof want.parameters?.['lumiCallbackNoteId'] === 'string' ? want.parameters['lumiCallbackNoteId'] as string : '';
    const paramNoteTitle = typeof want.parameters?.['lumiCallbackNoteTitle'] === 'string' ? want.parameters['lumiCallbackNoteTitle'] as string : '';
    const callback = buildEcosystemCallback(launched, paramCallbackApp, paramCallbackAction, paramNoteId, paramNoteTitle);

    if (launched.itemId) {
      AppStorage.setOrCreate('lumiEcosystemCallback', '');
      AppStorage.setOrCreate('lumiOpenItemId', launched.itemId);
      return;
    }
    if (launched.toolId) {
      AppStorage.setOrCreate('lumiEcosystemCallback', callback ? serializeEcosystemCallback(callback) : '');
      const paramUris = extractIncomingFileUris(
        want.parameters?.['ability.params.stream'],
        want.parameters?.['lumiIncomingFileUris'],
        want.parameters?.['lumiIncomingFileUri']
      );
      if (paramUris.length > 0) {
        try {
          await StorageService.init(this.context);
          const files: WorkspaceFile[] = await FileService.importUris(this.context, paramUris);
          AppStorage.setOrCreate('lumiOpenToolFilePaths', JSON.stringify(files.map((file: WorkspaceFile): string => file.path)));
        } catch (error) {
          AppStorage.setOrCreate('lumiOpenToolFilePaths', '');
          AppStorage.setOrCreate('lumiIncomingError', '跨应用传入文件失败：' + (error as Error).message);
          hilog.error(0x1040, 'LumiKit', 'Tool handoff file import failed: %{public}s', (error as Error).message);
        }
      } else {
        AppStorage.setOrCreate('lumiOpenToolFilePaths', '');
      }
      AppStorage.setOrCreate('lumiOpenToolId', launched.toolId);
      return;
    }
    if (/^lumikit:\/\//i.test(rawUri)) {
      return;
    }
    if (want.action !== 'ohos.want.action.sendData' && want.action !== 'ohos.want.action.viewData') {
      return;
    }
    try {
      await StorageService.init(this.context);
      const uris: string[] = [];
      if (want.action === 'ohos.want.action.sendData') {
        const data = await systemShare.getSharedData(want);
        for (const record of data.getRecords()) { if (record.uri) { uris.push(record.uri); } }
      } else if (want.uri) { uris.push(want.uri); }
      const files: WorkspaceFile[] = await FileService.importUris(this.context, uris);
      AppStorage.setOrCreate('lumiIncomingPaths', JSON.stringify(files.map((file: WorkspaceFile): string => file.path)));
    } catch (error) { AppStorage.setOrCreate('lumiIncomingError', '分享文件导入失败：' + (error as Error).message); hilog.error(0x1040, 'LumiKit', 'Shared file import failed: %{public}s', (error as Error).message); }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      this.mainWindow = stage.getMainWindowSync();
    } catch {
      hilog.error(0x1040, 'LumiKit', 'Unable to acquire main window');
    }
    stage.loadContent('pages/Index', (error) => {
      if (error.code) {
        hilog.error(0x1040, 'LumiKit', 'Unable to load main page, code %{public}d', error.code);
        return;
      }
      try {
        this.mainWindow?.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
      } catch {}
      this.updateInsets();
      try {
        this.mainWindow?.on('avoidAreaChange', this.avoidListener);
        this.avoidListening = true;
      } catch {}
      this.updateWindowStatus();
      AppStorage.setOrCreate('lumiWindowFocused', true);
      if (this.mainWindow && canIUse('SystemCapability.Window.SessionManager')) {
        try {
          this.mainWindow.on('windowStatusDidChange', this.windowStatusListener);
          this.windowStatusListening = true;
        } catch {}
        if (this.modernApi()) {
          try {
            this.mainWindow.onWindowFocusStateChange(this.windowFocusListener);
            this.windowFocusListening = true;
          } catch {}
        }
      }
      this.updateBars(this.context.config);
    });
  }

  onConfigurationUpdate(configuration: Configuration): void { this.updateBars(configuration); }

  private updateInsets(): void {
    if (!this.mainWindow) { return; }
    try {
      const system = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const indicator = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const bottom = Math.max(system.bottomRect.height, indicator.bottomRect.height);
      AppStorage.setOrCreate('lumiBottomInset', this.mainWindow.getUIContext().px2vp(bottom));
    } catch {}
  }

  private updateWindowStatus(status?: window.WindowStatusType): void {
    if (!this.mainWindow || !canIUse('SystemCapability.Window.SessionManager')) { return; }
    try {
      const resolved = status ?? this.mainWindow.getWindowStatus();
      AppStorage.setOrCreate('lumiFloatingWindow', resolved === window.WindowStatusType.FLOATING);
    } catch {}
  }

  private updateBars(configuration: Configuration): void {
    if (!this.mainWindow || deviceInfo.deviceType === '2in1') { return; }
    const dark = configuration.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const foreground = dark ? '#EDF3FF' : '#1D2D43';
    this.mainWindow.setWindowSystemBarProperties({
      statusBarColor: '#00000000', navigationBarColor: '#00000000',
      statusBarContentColor: foreground, navigationBarContentColor: foreground
    }).catch(() => { hilog.warn(0x1040, 'LumiKit', 'System bar appearance unavailable'); });
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow && this.avoidListening) { this.mainWindow.off('avoidAreaChange', this.avoidListener); }
    if (this.mainWindow && this.windowStatusListening) {
      try { this.mainWindow.off('windowStatusDidChange', this.windowStatusListener); } catch {}
    }
    if (this.mainWindow && this.windowFocusListening) {
      try { this.mainWindow.offWindowFocusStateChange(this.windowFocusListener); } catch {}
    }
    this.avoidListening = false;
    this.windowStatusListening = false;
    this.windowFocusListening = false;
    this.mainWindow = undefined;
  }
}
