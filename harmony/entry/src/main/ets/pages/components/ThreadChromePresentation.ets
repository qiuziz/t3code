/** Default roles of iOS 2.5.0's native stack header and thread body/editor. */
export const IOS_THREAD_HEADER_FONT_SIZE: number = 18;
export const IOS_THREAD_BODY_FONT_SIZE: number = 16;
export const IOS_THREAD_BODY_LINE_HEIGHT: number = 23;

/** The container and floating thread chrome must not both consume the same system inset. */
export function threadOwnedSystemInset(containerOwnsSystemInset: boolean, suppliedInset: number): number {
  return containerOwnsSystemInset || !Number.isFinite(suppliedInset) ? 0 : Math.max(0, suppliedInset);
}


/** Only thread message bodies and the two editors subscribe; global fp remains unchanged. */
export const THREAD_SYSTEM_FONT_SCALE_KEY: string = 't3ThreadSystemFontScale';
const MAX_NATIVE_FONT_SCALE: number = 3.2;

/** Source: iOS 2.5.0 appearancePreferences.ts:10–13, 65–71. */
export function normalizeIosThreadBaseFontSize(preferred?: number): number {
  return preferred !== undefined && Number.isFinite(preferred) ?
    Math.min(22, Math.max(11, Math.round(preferred))) : IOS_THREAD_BODY_FONT_SIZE;
}

export function normalizeThreadSystemFontScale(reported?: number): number {
  return reported !== undefined && Number.isFinite(reported) && reported > 0 ?
    Math.min(MAX_NATIVE_FONT_SCALE, reported) : 1;
}

/** Apply the system factor once, after resolving the role size. vp avoids automatic fp scaling. */
export function scopedThreadTextVp(roleSize: number, systemScale: number): string {
  const scaled: number = Math.round(roleSize * normalizeThreadSystemFontScale(systemScale) * 100) / 100;
  return String(scaled) + 'vp';
}

export function threadBodyFontVp(systemScale: number, preferred?: number): string {
  return scopedThreadTextVp(normalizeIosThreadBaseFontSize(preferred), systemScale);
}

export function threadBodyLineVp(systemScale: number, preferred?: number): string {
  const baseRatio: number = normalizeIosThreadBaseFontSize(preferred) / IOS_THREAD_BODY_FONT_SIZE;
  const lineHeight: number = Math.max(18, Math.round(IOS_THREAD_BODY_LINE_HEIGHT * baseRatio));
  return scopedThreadTextVp(lineHeight, systemScale);
}
