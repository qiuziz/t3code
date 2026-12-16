export const APP_LANGUAGE_KEY: string = 't3AppLanguage';
export const APP_DISPLAY_LANGUAGE_KEY: string = 't3AppDisplayLanguage';

export type AppLanguageChoice = 'system' | 'en' | 'zh-CN';
export type AppDisplayLanguage = 'en' | 'zh-CN';

export function normalizeAppLanguage(value: string): AppLanguageChoice {
  if (value === 'en' || value === 'zh-CN') {
    return value;
  }
  return 'system';
}

export function resolveAppLanguage(choice: AppLanguageChoice, systemLanguage: string): AppDisplayLanguage {
  if (choice !== 'system') {
    return choice;
  }
  const bits: string[] = systemLanguage.toLowerCase().replace(/_/g, '-').split('-');
  if (bits[0] !== 'zh' || bits.includes('hant')) {
    return 'en';
  }
  return bits.includes('hans') || (!bits.includes('tw') && !bits.includes('hk') &&
    !bits.includes('mo')) ? 'zh-CN' : 'en';
}

const CHINESE: Record<string, string> = {
  'Language': '语言',
  'System default': '跟随系统',
  'Settings': '设置',
  'General': '通用',
  'Navigation': '导航',
  'Workspace': '工作区',
  'Chats': '会话',
  'Pull requests': '拉取请求',
  'Issues': '问题',
  'Usage': '用量',
  'Workflows': '工作流',
  'New chat': '新建会话',
  'Appearance': '外观',
  'Connections': '连接',
  'Notifications': '通知',
  'Account': '账户',
  'Environments': '环境',
  'Back': '返回',
  'Back to Environments': '返回环境',
  'Search settings': '搜索设置',
  'Cancel': '取消',
  'Select a thread': '选择一个会话',
  'Choose a thread from the sidebar or start a new task.': '从侧边栏选择一个会话，或开始新任务。',
  'No threads yet': '暂无会话',
  'No results': '没有结果',
  'No threads in this filter': '当前筛选没有会话',
  'All environments': '所有环境',
  'All projects': '所有项目',
  'Search threads': '搜索会话',
  'Could not save language. Try again.': '无法保存语言，请重试。',
  'Language applies to the app interface.': '语言设置仅影响应用界面。',
  'Chat': '聊天',
  'Voice': '语音',
  'Agents': '智能体',
  'Providers': '模型提供方',
  'Threads': '会话管理',
  'Scheduled Tasks': '定时任务',
  'Workflow Runs': '工作流运行',
  'Archived': '已归档会话',
  'Archived threads': '已归档会话',
  'Projects': '项目',
  'About': '关于',
  'Color scheme': '色彩模式',
  'Themes': '主题风格',
  'System': '跟随系统',
  'Light': '浅色',
  'Dark': '深色',
  'Large composer controls': '大尺寸输入框按钮',
};

export function appText(locale: AppDisplayLanguage, english: string): string {
  if (locale !== 'zh-CN') {
    return english;
  }
  return CHINESE[english] ?? english;
}

export function appLanguageChoiceLabel(choice: AppLanguageChoice, locale: AppDisplayLanguage): string {
  if (choice === 'system') {
    return appText(locale, 'System default');
  }
  return choice === 'zh-CN' ? '简体中文' : 'English';
}
