import { promptAction } from '@kit.ArkUI';
import type { DialogPresenter, UIContext } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';

/** A button shared by the modern DialogPresenter path and the 26.0.0 fallback. */
export interface LumiDialogButton {
  text: string;
  color: ResourceStr;
  /** Responds to Enter/Space on 2in1 devices when the dialog owns focus. */
  primary?: boolean;
}

interface LumiPresentButton {
  value: string;
  fontColor?: ResourceStr;
  primary?: boolean;
  action: () => void;
}

interface LumiPresentSheet {
  title: string;
  action: () => void;
}

/**
 * One dialog entry point for the app. API 26.0.1+ uses UIContext.getDialogPresenter();
 * 26.0.0 devices keep the promptAction implementation with identical results.
 */
export class LumiDialog {
  private static modern(): boolean {
    try { return deviceInfo.apiAvailable('26.0.1'); } catch (_) { return false; }
  }

  static async show(ui: UIContext, title: string, message: string, buttons: LumiDialogButton[]): Promise<number> {
    if (!buttons.length) { return -1; }
    if (LumiDialog.modern()) {
      try {
        return await LumiDialog.present(ui, title, message, buttons);
      } catch (_) {
        // Fall through when the presenter is unavailable on this window.
      }
    }
    const legacyButtons: promptAction.Button[] = buttons.map((button: LumiDialogButton): promptAction.Button => {
      const legacy: promptAction.Button = { text: button.text, color: button.color };
      if (button.primary !== undefined) { legacy.primary = button.primary; }
      return legacy;
    });
    const result = await ui.getPromptAction().showDialog({ title: title, message: message, buttons: legacyButtons });
    return result.index;
  }

  static async confirm(ui: UIContext, title: string, message: string, confirmText: string,
    cancelText: string = '取消', destructive: boolean = false): Promise<boolean> {
    const index = await LumiDialog.show(ui, title, message, [
      { text: cancelText, color: $r('app.color.text_secondary') },
      { text: confirmText, color: destructive ? $r('app.color.error') : $r('app.color.brand'), primary: true }
    ]);
    return index === 1;
  }

  static async notice(ui: UIContext, title: string, message: string): Promise<void> {
    await LumiDialog.show(ui, title, message, [
      { text: '知道了', color: $r('app.color.brand'), primary: true }
    ]);
  }

  /** Action-sheet style selection. Returns the chosen index or -1 when dismissed. */
  static async choose(ui: UIContext, title: string, items: string[]): Promise<number> {
    if (!items.length) { return -1; }
    if (LumiDialog.modern()) {
      try {
        return await LumiDialog.presentSheets(ui, title, items);
      } catch (_) {
        // Fall through to the promptAction menu.
      }
    }
    const menu: promptAction.ActionMenuOptions = {
      title: title,
      buttons: [{ text: items[0], color: $r('app.color.brand') }]
    };
    for (let index = 1; index < items.length && index < 6; index++) {
      menu.buttons.push({ text: items[index], color: $r('app.color.brand') });
    }
    const result = await ui.getPromptAction().showActionMenu(menu);
    return result.index;
  }

  private static dismissQuietly(presenter: DialogPresenter, dialogId: number): void {
    if (dialogId < 0) { return; }
    try { presenter.dismiss(dialogId).catch(() => {}); } catch (_) {}
  }

  private static present(ui: UIContext, title: string, message: string, buttons: LumiDialogButton[]): Promise<number> {
    return new Promise<number>((resolve, reject) => {
      const presenter = ui.getDialogPresenter();
      let settled = false;
      let dialogId = -1;
      const finish = (index: number): void => {
        if (settled) { return; }
        settled = true;
        LumiDialog.dismissQuietly(presenter, dialogId);
        resolve(index);
      };
      const dialogButtons: LumiPresentButton[] = buttons.map((button: LumiDialogButton, index: number) => {
        const item: LumiPresentButton = {
          value: button.text,
          fontColor: button.color,
          primary: button.primary === true,
          action: (): void => { finish(index); }
        };
        return item;
      });
      presenter.present({
        title: title,
        message: { content: message },
        buttons: dialogButtons,
        onDidDisappear: (): void => { finish(-1); }
      }).then((result) => {
        dialogId = result.dialogId;
        if (settled) { LumiDialog.dismissQuietly(presenter, dialogId); }
      }).catch((error: Error) => {
        if (!settled) { reject(error); }
      });
    });
  }

  private static presentSheets(ui: UIContext, title: string, items: string[]): Promise<number> {
    return new Promise<number>((resolve, reject) => {
      const presenter = ui.getDialogPresenter();
      let settled = false;
      let dialogId = -1;
      const finish = (index: number): void => {
        if (settled) { return; }
        settled = true;
        LumiDialog.dismissQuietly(presenter, dialogId);
        resolve(index);
      };
      const sheets: LumiPresentSheet[] = items.map((text: string, index: number) => {
        const item: LumiPresentSheet = { title: text, action: (): void => { finish(index); } };
        return item;
      });
      presenter.present({
        title: title,
        sheets: sheets,
        onDidDisappear: (): void => { finish(-1); }
      }).then((result) => {
        dialogId = result.dialogId;
        if (settled) { LumiDialog.dismissQuietly(presenter, dialogId); }
      }).catch((error: Error) => {
        if (!settled) { reject(error); }
      });
    });
  }
}
