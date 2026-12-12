import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { refreshActivityForm, retainActivityForm, widgetData } from './WidgetSnapshot';

export default class T3ActivityFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id: Object | undefined = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    if (typeof id === 'string') {
      retainActivityForm(this.context, id, false);
    }
    return widgetData(this.context);
  }

  onUpdateForm(formId: string): void {
    refreshActivityForm(this.context, formId);
  }

  onRemoveForm(formId: string): void {
    retainActivityForm(this.context, formId, true);
  }
}
