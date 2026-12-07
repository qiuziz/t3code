import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

/**
 * The thread top bar's terminal control, matching iOS `threadTerminalMenu`: project scripts,
 * the sessions already open for this thread, and a new terminal. A thread with no scripts and
 * a single session opens that session directly instead of showing a one-item menu.
 */

/** The parts of contracts `ProjectScript` the menu renders. */
export interface ProjectScriptView {
  id: string;
  name: string;
  command: string;
  icon: string;
  runOnWorktreeCreate: boolean;
  runOnSettle: boolean;
}

/** One open session; mirrors apps/mobile `TerminalMenuSession` without the client-runtime type. */
export interface TerminalSessionSummaryView {
  terminalId: string;
  status: string;
  cwd: string;
  hasRunningSubprocess: boolean;
  /** The server's label when it had one; empty falls back to `Terminal N`. */
  label: string;
}

/** The digits of a `term-N` / `terminal-N` id; empty for an id the app did not allocate. */
function terminalIdDigits(terminalId: string): string {
  const lower: string = terminalId.toLowerCase();
  let body: string = '';
  if (lower.startsWith('terminal-')) {
    body = lower.substring('terminal-'.length);
  } else if (lower.startsWith('term-')) {
    body = lower.substring('term-'.length);
  } else {
    return '';
  }
  let digits: string = '';
  for (let i: number = 0; i < body.length; i++) {
    const code: number = body.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      break;
    }
    digits += body.charAt(i);
  }
  return digits;
}

/** shared terminalLabels `getTerminalLabel`: `term-3` reads as `Terminal 3`. */
export function terminalSessionLabel(terminalId: string): string {
  const digits: string = terminalIdDigits(terminalId);
  if (digits.length > 0) {
    return `Terminal ${digits}`;
  }
  return terminalId;
}

/** shared terminalLabelsCopy `resolveTerminalSessionLabel` with only the id to go on. */
export function terminalSessionDisplayLabel(terminalId: string, serverLabel: string): string {
  const trimmed: string = serverLabel.trim();
  return trimmed.length > 0 ? trimmed : terminalSessionLabel(terminalId);
}

/** apps/mobile `getTerminalStatusLabel`. */
export function terminalSessionStatusLabel(
  status: string,
  hasRunningSubprocess: boolean,
): string {
  if (status === 'running') {
    return hasRunningSubprocess ? 'Task running' : 'Ready';
  }
  if (status === 'starting') {
    return 'Starting';
  }
  if (status === 'exited') {
    return 'Exited';
  }
  if (status === 'error') {
    return 'Error';
  }
  return 'Not started';
}

/** shared projectScriptsCopy `projectScriptMenuLabel`. */
export function projectScriptMenuLabel(script: ProjectScriptView): string {
  if (script.runOnWorktreeCreate && script.runOnSettle) {
    return `${script.name} (setup, on settle)`;
  }
  if (script.runOnWorktreeCreate) {
    return `${script.name} (setup)`;
  }
  if (script.runOnSettle) {
    return `${script.name} (on settle)`;
  }
  return script.name;
}

/** The basename the menu shows beside a session's status. */
export function terminalSessionPath(cwd: string): string {
  const normalized: string = cwd.replace(/\/+$/, '');
  if (normalized.length === 0) {
    return cwd.length > 0 ? '/' : '';
  }
  const segments: string[] = normalized.split('/');
  return segments[segments.length - 1];
}

@Component
export struct ThreadHeaderTerminalButton {
  @Prop canOpenTerminal: boolean = false;
  /** contracts operate scope: guarded menu entries stay visible but disabled without it. */
  @Prop canOperate: boolean = false;
  @Prop projectScripts: ProjectScriptView[] = [];
  @Prop terminalSessions: TerminalSessionSummaryView[] = [];
  @Prop activeTerminalId: string = '';

  onOpenTerminal: (terminalId: string) => void = (_terminalId: string): void => {};
  onOpenNewTerminal: () => void = (): void => {};
  onRunProjectScript: (script: ProjectScriptView) => void = (_script: ProjectScriptView): void => {};

  /** iOS always offers the menu; a bare thread's only entry is its one session, so open it. */
  private showsMenu(): boolean {
    return this.projectScripts.length > 0 || this.terminalSessions.length > 1;
  }

  private sessionSubtitle(session: TerminalSessionSummaryView): string {
    const status: string = terminalSessionStatusLabel(session.status, session.hasRunningSubprocess);
    const path: string = terminalSessionPath(session.cwd);
    return path.length > 0 ? `${status} · ${path}` : status;
  }

  private openActiveSession(): void {
    const terminalId: string = this.activeTerminalId.length > 0
      ? this.activeTerminalId
      : (this.terminalSessions.length > 0 ? this.terminalSessions[0].terminalId : '');
    this.onOpenTerminal(terminalId);
  }

  @Builder
  private MenuRow(title: string, subtitle: string, enabled: boolean) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(enabled ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
      if (subtitle.length > 0) {
        Text(subtitle)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 });
  }

  @Builder
  TerminalMenu() {
    Menu() {
      MenuItemGroup({ header: 'Project scripts' }) {
        if (this.projectScripts.length === 0) {
          MenuItem(this.MenuRow('No project scripts', 'This project has no saved scripts yet', false))
            .enabled(false);
        } else {
          ForEach(
            this.projectScripts,
            (script: ProjectScriptView) => {
              MenuItem(this.MenuRow(projectScriptMenuLabel(script), script.command, this.canOperate))
                .enabled(this.canOperate)
                .onClick((): void => {
                  this.onRunProjectScript(script);
                });
            },
            (script: ProjectScriptView): string => script.id,
          );
        }
      }

      if (this.terminalSessions.length > 0) {
        MenuItemGroup({ header: 'Sessions' }) {
          ForEach(
            this.terminalSessions,
            (session: TerminalSessionSummaryView) => {
              MenuItem(
                this.MenuRow(
                  terminalSessionDisplayLabel(session.terminalId, session.label),
                  this.sessionSubtitle(session),
                  true,
                ),
              )
                .onClick((): void => {
                  this.onOpenTerminal(session.terminalId);
                });
            },
            (session: TerminalSessionSummaryView): string => `${session.terminalId}|${session.status}`,
          );
        }
      }

      MenuItem(this.MenuRow('New terminal', 'Start another shell for this thread', this.canOperate))
        .enabled(this.canOperate)
        .onClick((): void => {
          this.onOpenNewTerminal();
        });
    }
    .width(280);
  }

  build() {
    if (this.canOpenTerminal) {
      if (this.showsMenu()) {
        Row() {
          NativeIcon({ name: NativeIcons.TERMINAL, glyphSize: 18, color: IosTheme.FOREGROUND });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Terminal')
        .bindMenu(this.TerminalMenu);
      } else {
        Row() {
          NativeIcon({ name: NativeIcons.TERMINAL, glyphSize: 18, color: IosTheme.FOREGROUND });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Terminal')
        .onClick((): void => {
          this.openActiveSession();
        });
      }
    } else {
      // Keep the iOS capsule slot even before a workspace root is ready.
      Row() {
        NativeIcon({ name: NativeIcons.TERMINAL, glyphSize: 18, color: IosTheme.FOREGROUND_MUTED });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .opacity(0.55)
      .accessibilityText('Terminal unavailable');
    }
  }
}
