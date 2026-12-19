import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { LumiWidgetSnapshot } from './WidgetSnapshotModels';

const WIDGET_PREFS = 'lumikit_widget_snapshot';
const KEY_SNAPSHOT = 'snapshot';
const KEY_FORM_IDS = 'formIds';

export class WidgetSnapshotStore {
  static async load(ctx: common.Context): Promise<LumiWidgetSnapshot> {
    try {
      const store = await preferences.getPreferences(ctx, WIDGET_PREFS);
      const raw = await store.get(KEY_SNAPSHOT, '') as string;
      if (!raw) { return new LumiWidgetSnapshot(); }
      const parsed = JSON.parse(raw) as LumiWidgetSnapshot;
      if (!parsed || typeof parsed.summaryLine !== 'string') { return new LumiWidgetSnapshot(); }
      const snapshot = new LumiWidgetSnapshot();
      snapshot.pendingTasks = Number.isFinite(parsed.pendingTasks) ? parsed.pendingTasks : 0;
      snapshot.incompletePacks = Number.isFinite(parsed.incompletePacks) ? parsed.incompletePacks : 0;
      snapshot.expiringItems = Number.isFinite(parsed.expiringItems) ? parsed.expiringItems : 0;
      snapshot.latestFileName = typeof parsed.latestFileName === 'string' ? parsed.latestFileName : '';
      snapshot.summaryLine = parsed.summaryLine || '无需账号 · 本地处理';
      snapshot.updatedAt = Number.isFinite(parsed.updatedAt) ? parsed.updatedAt : 0;
      return snapshot;
    } catch (_) {
      return new LumiWidgetSnapshot();
    }
  }

  private static async readFormIds(store: preferences.Preferences): Promise<string[]> {
    try {
      const raw = await store.get(KEY_FORM_IDS, '[]') as string;
      const list = JSON.parse(raw) as string[];
      if (!Array.isArray(list)) { return []; }
      return list.filter((id: string): boolean => typeof id === 'string' && id.length > 0).slice(0, 50);
    } catch (_) {
      return [];
    }
  }

  static async addFormId(ctx: common.Context, formId: string): Promise<void> {
    if (!formId) { return; }
    try {
      const store = await preferences.getPreferences(ctx, WIDGET_PREFS);
      const ids = await WidgetSnapshotStore.readFormIds(store);
      if (!ids.includes(formId)) {
        const next = [formId].concat(ids).slice(0, 50);
        await store.put(KEY_FORM_IDS, JSON.stringify(next));
        await store.flush();
      }
    } catch (_) {}
  }

  static async removeFormId(ctx: common.Context, formId: string): Promise<void> {
    if (!formId) { return; }
    try {
      const store = await preferences.getPreferences(ctx, WIDGET_PREFS);
      const ids = (await WidgetSnapshotStore.readFormIds(store)).filter((entry: string): boolean => entry !== formId);
      await store.put(KEY_FORM_IDS, JSON.stringify(ids));
      await store.flush();
    } catch (_) {}
  }

  static async pushToForm(formId: string, snapshot: LumiWidgetSnapshot): Promise<boolean> {
    if (!formId || !canIUse('SystemCapability.Ability.Form')) { return false; }
    try {
      const binding = formBindingData.createFormBindingData(snapshot as Object);
      await formProvider.updateForm(formId, binding);
      return true;
    } catch (_) {
      return false;
    }
  }

  static async saveAndPush(ctx: common.Context, snapshot: LumiWidgetSnapshot): Promise<void> {
    try {
      const store = await preferences.getPreferences(ctx, WIDGET_PREFS);
      await store.put(KEY_SNAPSHOT, JSON.stringify(snapshot));
      await store.flush();
      if (!canIUse('SystemCapability.Ability.Form')) { return; }
      const ids = await WidgetSnapshotStore.readFormIds(store);
      if (!ids.length) { return; }
      const binding = formBindingData.createFormBindingData(snapshot as Object);
      const activeIds: string[] = [];
      let pruned = false;
      for (let i = 0; i < ids.length; i++) {
        try {
          await formProvider.updateForm(ids[i], binding);
          activeIds.push(ids[i]);
        } catch (_) {
          pruned = true;
        }
      }
      if (pruned) {
        await store.put(KEY_FORM_IDS, JSON.stringify(activeIds));
        await store.flush();
      }
    } catch (_) {}
  }
}
