import {
  fileIconResource,
  FILE_ICON_BY_EXTENSION,
  FILE_ICON_BY_NAME,
  VIDEO_FILE_EXTENSIONS,
} from './FileIconAssets';
import { NativeIcon, NativeIcons } from './NativeIcons';
import { IosTheme } from './IosTheme';

/** Directory rows keep the system folder glyph, tinted like the iOS tree. */
function directoryIconColor(): string {
  return IosTheme.isDark ? '#94A3B8' : '#64748B';
}
/** `a/b.ts:12:3` links point at a position; the icon follows the file name. */
const POSITION_SUFFIX_PATTERN: RegExp = /:\d+(?::\d+)?$/;

function basenameOf(path: string): string {
  const normalized: string = path.replace(/\\/g, '/');
  const slash: number = normalized.lastIndexOf('/');
  return slash < 0 ? normalized : normalized.substring(slash + 1);
}

function isVideoExtension(name: string): boolean {
  const dot: number = name.lastIndexOf('.');
  if (dot < 0) {
    return false;
  }
  const extension: string = name.substring(dot + 1).toLowerCase();
  return VIDEO_FILE_EXTENSIONS.indexOf(extension) >= 0;
}

/**
 * Mirrors apps/mobile `resolveMarkdownFileIcon`: video first, then exact file
 * names, then the longest suffix that has an icon (`spec.ts` before `ts`).
 */
export function resolveFileIconKey(path: string): string {
  const basename: string = basenameOf(path).replace(POSITION_SUFFIX_PATTERN, '').toLowerCase();
  if (isVideoExtension(basename)) {
    return 'video';
  }
  const exact: string | undefined = FILE_ICON_BY_NAME.get(basename);
  if (exact !== undefined) {
    return exact;
  }
  if (basename.startsWith('tsconfig.') && basename.endsWith('.json')) {
    return 'typescript';
  }
  const segments: string[] = basename.split('.');
  for (let index: number = 1; index < segments.length; index++) {
    const icon: string | undefined = FILE_ICON_BY_EXTENSION.get(segments.slice(index).join('.'));
    if (icon !== undefined) {
      return icon;
    }
  }
  return 'default';
}

/** The Pierre file icon the official clients show, at the size the row asks for. */
@Component
export struct FileIcon {
  @Prop path: string = '';
  @Prop kind: string = 'file';
  /** `size` collides with CustomComponent's own attribute, so it is named. */
  @Prop iconSize: number = 16;

  build() {
    if (this.kind === 'directory') {
      NativeIcon({
        name: NativeIcons.FOLDER,
        glyphSize: this.iconSize,
        color: directoryIconColor(),
      })
    } else {
      Image(fileIconResource(resolveFileIconKey(this.path)))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .accessibilityLevel('no')
    }
  }
}
