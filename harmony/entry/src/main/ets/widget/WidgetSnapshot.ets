import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';

const STORE: string = 't3.activity-widget';
const FORM_IDS: string = 'ids';
const AGENTS: string = 'agents';
const LIMITS: string = 'limits';

export function widgetData(context: common.Context): formBindingData.FormBindingData {
  let agents: string = 'Agent activity unavailable';
  let limits: string = 'Usage limits unavailable';
  try {
    const p: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE });
    const savedAgents: preferences.ValueType = p.getSync(AGENTS, agents);
    const savedLimits: preferences.ValueType = p.getSync(LIMITS, limits);
    if (typeof savedAgents === 'string') {
      agents = savedAgents;
    }
    if (typeof savedLimits === 'string') {
      limits = savedLimits;
    }
  } catch (_caught) {
  }
  return formBindingData.createFormBindingData(JSON.stringify({ agents: agents, limits: limits }));
}

function readIds(p: preferences.Preferences): string[] {
  const raw: preferences.ValueType = p.getSync(FORM_IDS, '');
  if (typeof raw !== 'string') {
    return [];
  }
  return raw.split(',').filter((value: string): boolean => /^[0-9]{1,24}$/.test(value));
}

export function retainActivityForm(context: common.Context, formId: string, remove: boolean): void {
  if (!/^[0-9]{1,24}$/.test(formId)) {
    return;
  }
  try {
    const p: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE });
    const ids: string[] = readIds(p).filter((id: string): boolean => id !== formId);
    if (!remove) {
      ids.push(formId);
    }
    p.putSync(FORM_IDS, ids.slice(-32).join(','));
    void p.flush().catch((): void => {});
  } catch (_caught) {
  }
}

export function refreshActivityForm(context: common.Context, formId: string): void {
  if (/^[0-9]{1,24}$/.test(formId)) {
    void formProvider.updateForm(formId, widgetData(context)).catch((): void => {});
  }
}

function writeWidgetDisplay(context: common.Context, key: string, value: string): void {
  try {
    const p: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE });
    if (p.getSync(key, '') === value) {
      return;
    }
    p.putSync(key, value);
    void p.flush().catch((): void => {});
    for (const id of readIds(p)) {
      refreshActivityForm(context, id);
    }
  } catch (_caught) {
  }
}

export function writeWidgetAgentCount(context: common.Context, count: number): void {
  writeWidgetDisplay(context, AGENTS, 'Last synced: ' + Math.max(0, count) + ' active');
}

export function writeWidgetLimit(context: common.Context, remainingPercent: number): void {
  const value: string = Number.isFinite(remainingPercent) && remainingPercent >= 0 && remainingPercent <= 100
    ? 'Last viewed: ' + Math.round(remainingPercent) + '% min. remaining'
    : 'Usage limits unavailable';
  writeWidgetDisplay(context, LIMITS, value);
}
