import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { LumiWidgetSnapshot } from '../core/WidgetSnapshotModels';
import { WidgetSnapshotStore } from '../core/WidgetSnapshotStore';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = want.parameters?.[formInfo.FormParam.IDENTITY_KEY]
      ? String(want.parameters[formInfo.FormParam.IDENTITY_KEY])
      : '';
    if (formId) {
      this.refreshForm(formId).catch(() => {});
    }
    return formBindingData.createFormBindingData(new LumiWidgetSnapshot() as Object);
  }

  onCastToNormalForm(formId: string): void {
    this.refreshForm(formId).catch(() => {});
  }

  onUpdateForm(formId: string): void {
    this.refreshForm(formId).catch(() => {});
  }

  onFormEvent(formId: string, _message: string): void {
    this.refreshForm(formId).catch(() => {});
  }

  onRemoveForm(formId: string): void {
    WidgetSnapshotStore.removeFormId(this.context, formId).catch(() => {});
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }

  private async refreshForm(formId: string): Promise<void> {
    if (!formId) { return; }
    await WidgetSnapshotStore.addFormId(this.context, formId);
    const snapshot = await WidgetSnapshotStore.load(this.context);
    await WidgetSnapshotStore.pushToForm(formId, snapshot);
  }
}
