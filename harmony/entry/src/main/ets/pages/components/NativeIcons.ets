import { IosTheme } from './IosTheme';
/**
 * The app's icon vocabulary, drawn with HarmonyOS system symbols so every
 * surface uses the same native weight and shape instead of hand-built strokes.
 *
 * Keys are semantic: the thread list, the composer and the work timeline name
 * the same idea with the same key, so an icon change lands everywhere at once.
 * The mapping comments name the SF Symbol the iOS client uses, which keeps
 * parity review mechanical.
 */
export class NativeIcons {
  static readonly SEARCH: string = 'search'; // magnifyingglass
  static readonly CLOSE: string = 'close'; // xmark
  static readonly COMPOSE: string = 'compose'; // square.and.pencil
  static readonly PLUS: string = 'plus'; // plus
  static readonly BACK: string = 'back'; // chevron.left
  static readonly CHEVRON_DOWN: string = 'chevronDown'; // chevron.down
  static readonly CHEVRON_UP: string = 'chevronUp'; // chevron.up
  static readonly CHEVRON_RIGHT: string = 'chevronRight'; // chevron.right
  static readonly MENU: string = 'menu'; // line.3.horizontal
  static readonly SIDEBAR_MAXIMIZE: string = 'sidebarMaximize'; // arrow.up.left.and.arrow.down.right (iOS useSidebarToggle.ts:21)
  static readonly SIDEBAR_LEFT: string = 'sidebarLeft'; // sidebar.left (iOS useSidebarToggle.ts:21)
  static readonly MORE: string = 'more'; // ellipsis

  static readonly FOLDER: string = 'folder'; // folder
  static readonly FILES: string = 'files'; // doc.text
  static readonly TERMINAL: string = 'terminal'; // apple.terminal (system has no terminal; code.slash)
  static readonly BRANCH: string = 'branch'; // arrow.triangle.branch (closest: arrow.triangle.merge)
  static readonly PULL_REQUESTS: string = 'pullRequests'; // arrow.triangle.pull
  static readonly PR_BADGE_OPEN: string = 'prBadgeOpen';
  static readonly PR_BADGE_DRAFT: string = 'prBadgeDraft';
  static readonly PR_BADGE_CLOSED: string = 'prBadgeClosed';
  static readonly PR_BADGE_MERGED: string = 'prBadgeMerged';
  static readonly PR_BADGE_STACK: string = 'prBadgeStack';

  static readonly THREADS: string = 'threads'; // text.bubble
  static readonly USAGE: string = 'usage'; // chart.bar.xaxis
  static readonly SETTINGS: string = 'settings'; // gearshape

  static readonly PIN: string = 'pin'; // pin.fill
  static readonly CLOCK: string = 'clock'; // clock
  static readonly ALARM: string = 'alarm'; // alarm
  static readonly REFRESH: string = 'refresh'; // arrow.clockwise
  static readonly LINK: string = 'link'; // link
  static readonly BELL: string = 'bell'; // bell
  static readonly GLOBE: string = 'globe'; // globe (system: globe.and.keyboard)
  static readonly TRASH: string = 'trash'; // trash
  static readonly PLAY: string = 'play'; // play.fill
  static readonly SEND: string = 'send'; // arrow.up.circle.fill
  static readonly MIC: string = 'mic'; // mic

  // Thread status icons (apps/mobile thread-list-v2-items STATUS_LABEL_BY_STATUS).
  static readonly STATUS_WORKING: string = 'statusWorking'; // circle.dashed
  static readonly STATUS_WAITING: string = 'statusWaiting'; // circle.dashed.inset.filled
  static readonly STATUS_DONE: string = 'statusDone'; // checkmark.circle
  static readonly STATUS_FAILED: string = 'statusFailed'; // exclamationmark.circle
  static readonly STATUS_APPROVAL: string = 'statusApproval'; // exclamationmark.shield
  static readonly STATUS_INPUT: string = 'statusInput'; // questionmark.bubble
  static readonly STATUS_REQUEST: string = 'statusRequest'; // person.crop.circle
  static readonly LOCK: string = 'lock'; // lock
  static readonly PEOPLE: string = 'people'; // person.2

  // The row's host line and the work timeline's row kinds.
  static readonly HOST: string = 'host'; // display
  static readonly MACHINE_LAPTOP: string = 'machineLaptop'; // laptopcomputer
  static readonly MACHINE_SERVER: string = 'machineServer'; // server.rack
  static readonly WORK_THINKING: string = 'workThinking'; // brain
  static readonly WORK_TOOL: string = 'workTool'; // wrench.and.screwdriver
  static readonly WORK_SEARCH: string = 'workSearch'; // magnifyingglass
  static readonly WORK_READ: string = 'workRead'; // doc.text
  static readonly WORK_FILE: string = 'workFile'; // doc.text
  static readonly WORK_WEB: string = 'workWeb'; // globe
  static readonly DOT: string = 'dot'; // circle.fill
}

@Component
export struct NativeIcon {
  @Prop name: string = NativeIcons.DOT;
  /** `size` collides with CustomComponent's own attribute, so the glyph size is named. */
  @Prop glyphSize: number = 18;
  @Prop color: string = '';

  /** The system symbol behind a semantic key; unknown keys fall back to a dot. */
  private symbol(): Resource {
    switch (this.name) {
      case NativeIcons.SEARCH:
      case NativeIcons.WORK_SEARCH:
        return $r('sys.symbol.magnifyingglass');
      case NativeIcons.CLOSE:
        return $r('sys.symbol.xmark');
      case NativeIcons.COMPOSE:
        return $r('sys.symbol.square_and_pencil');
      case NativeIcons.PLUS:
        return $r('sys.symbol.plus');
      case NativeIcons.BACK:
        return $r('sys.symbol.chevron_left');
      case NativeIcons.CHEVRON_DOWN:
        return $r('sys.symbol.chevron_down');
      case NativeIcons.CHEVRON_UP:
        return $r('sys.symbol.chevron_up');
      case NativeIcons.CHEVRON_RIGHT:
        return $r('sys.symbol.chevron_right');
      case NativeIcons.MENU:
        return $r('sys.symbol.line_3_horizontal');
      case NativeIcons.MORE:
        return $r('sys.symbol.dot_grid_1x2');
      case NativeIcons.FOLDER:
        return $r('sys.symbol.folder');
      case NativeIcons.FILES:
      case NativeIcons.WORK_READ:
      case NativeIcons.WORK_FILE:
        return $r('sys.symbol.doc_text');
      case NativeIcons.TERMINAL:
        return $r('sys.symbol.code_slash');
      case NativeIcons.BRANCH:
      case NativeIcons.PULL_REQUESTS:
        return $r('sys.symbol.arrow_triangle_divide');
      case NativeIcons.THREADS:
        return $r('sys.symbol.text_bubble_left_2');
      case NativeIcons.USAGE:
        return $r('sys.symbol.histogram');
      case NativeIcons.SETTINGS:
        return $r('sys.symbol.gearshape');
      case NativeIcons.PIN:
        return $r('sys.symbol.pin');
      case NativeIcons.CLOCK:
        return $r('sys.symbol.clock');
      case NativeIcons.ALARM:
        return $r('sys.symbol.alarm');
      case NativeIcons.REFRESH:
        return $r('sys.symbol.arrow_clockwise');
      case NativeIcons.LINK:
        return $r('sys.symbol.link');
      case NativeIcons.BELL:
        return $r('sys.symbol.bell');
      case NativeIcons.GLOBE:
      case NativeIcons.WORK_WEB:
        return $r('sys.symbol.globe_and_keyboard');
      case NativeIcons.TRASH:
        return $r('sys.symbol.trash');
      case NativeIcons.PLAY:
        return $r('sys.symbol.play_fill');
      case NativeIcons.SEND:
        return $r('sys.symbol.arrow_up_circle_fill');
      case NativeIcons.MIC:
        return $r('sys.symbol.mic');
      case NativeIcons.STATUS_WORKING:
        return $r('sys.symbol.circle_dashed');
      case NativeIcons.STATUS_WAITING:
        return $r('sys.symbol.dot_circle');
      case NativeIcons.STATUS_DONE:
        return $r('sys.symbol.checkmark_circle');
      case NativeIcons.STATUS_FAILED:
        return $r('sys.symbol.exclamationmark_circle');
      case NativeIcons.STATUS_APPROVAL:
        return $r('sys.symbol.exclamationmark_shield_fill');
      case NativeIcons.STATUS_INPUT:
        return $r('sys.symbol.questionmark_circle');
      case NativeIcons.STATUS_REQUEST:
        return $r('sys.symbol.person_crop_circle_fill');
      case NativeIcons.LOCK:
        return $r('sys.symbol.lock');
      case NativeIcons.PEOPLE:
        return $r('sys.symbol.person_2');
      case NativeIcons.HOST:
        return $r('sys.symbol.display');
      case NativeIcons.WORK_THINKING:
        return $r('sys.symbol.lightbulb');
      case NativeIcons.WORK_TOOL:
        return $r('sys.symbol.wrench_and_screwdriver');
      default:
        return $r('sys.symbol.dot_circle');
    }
  }

  
  private resolvedColor(): string {
    if (this.color.length > 0) {
      return this.color;
    }
    return IosTheme.FOREGROUND;
  }

  private navSvgResource(): Resource | null {
    switch (this.name) {
      case NativeIcons.PR_BADGE_OPEN:
        return $r('app.media.t3_nav_git');
      case NativeIcons.PR_BADGE_DRAFT:
        return $r('app.media.t3_pr_badge_draft');
      case NativeIcons.PR_BADGE_CLOSED:
        return $r('app.media.t3_pr_badge_closed');
      case NativeIcons.PR_BADGE_MERGED:
        return $r('app.media.t3_pr_badge_merged');
      case NativeIcons.PR_BADGE_STACK:
        return $r('app.media.t3_pr_badge_stack');
    }
    if (this.name === NativeIcons.SIDEBAR_MAXIMIZE) {
      return $r('app.media.t3_sidebar_maximize');
    }
    if (this.name === NativeIcons.SIDEBAR_LEFT) {
      return $r('app.media.t3_sidebar_left');
    }
    if (this.name === NativeIcons.TERMINAL) {
      return $r('app.media.t3_nav_terminal');
    }
    if (this.name === NativeIcons.BRANCH || this.name === NativeIcons.PULL_REQUESTS) {
      return $r('app.media.t3_nav_git');
    }
    if (this.name === NativeIcons.FOLDER) {
      return $r('app.media.t3_nav_folder');
    }
    if (this.name === NativeIcons.MACHINE_LAPTOP) {
      return $r('app.media.t3_machine_laptop');
    }
    if (this.name === NativeIcons.MACHINE_SERVER) {
      return $r('app.media.t3_machine_server');
    }
    return null;
  }

  private svgBoxSize(): number {
    return this.name.startsWith('prBadge') ? this.glyphSize : this.glyphSize + 2;
  }

  build() {
    if (this.navSvgResource() !== null) {
      Image(this.navSvgResource()!)
        .width(this.svgBoxSize())
        .height(this.svgBoxSize())
        .objectFit(ImageFit.Contain)
        .fillColor(this.resolvedColor())
        .draggable(false)
        .accessibilityLevel('no');
    } else {
      SymbolGlyph(this.symbol())
        .fontSize(this.glyphSize)
        .fontColor([this.resolvedColor()]);
    }
  }
}

/** Map portable PR role names to the dedicated native/tintable media keys. */
export function pullRequestBadgeIcon(glyph: string): string {
  switch (glyph) {
    case 'draft': return NativeIcons.PR_BADGE_DRAFT;
    case 'closed': return NativeIcons.PR_BADGE_CLOSED;
    case 'merged': return NativeIcons.PR_BADGE_MERGED;
    case 'stack': return NativeIcons.PR_BADGE_STACK;
    default: return NativeIcons.PR_BADGE_OPEN;
  }
}

export function pullRequestBadgeTint(state: string, draft: boolean, muted: string): string {
  if (state === 'open' && draft) {
    return muted;
  }
  // The same adaptive emerald/rose/violet state tones as the iOS accessory.
  switch (state) {
    case 'open': return IosTheme.isDark ? '#34D399' : '#059669';
    case 'closed': return IosTheme.isDark ? '#FB7185' : '#E11D48';
    case 'merged': return IosTheme.isDark ? '#A78BFA' : '#7C3AED';
    default: return muted;
  }
}

/** iOS ENVIRONMENT_MACHINE_SYMBOLS mapped onto the glyphs this client draws. */
export function machineIconNameForKind(kind: string): string {
  switch (kind) {
    case 'laptop':
      return NativeIcons.MACHINE_LAPTOP;
    case 'linux':
      return NativeIcons.TERMINAL;
    case 'desktop':
    case 'mac-mini':
    case 'mac-studio':
      return NativeIcons.HOST;
    default:
      return NativeIcons.MACHINE_SERVER;
  }
}
