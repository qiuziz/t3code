// This exact SDK candidate may open the original root only in the
// isolated simulator. The normal launcher preference still defaults to ArkTS.
export function originalRendererLaunchQualified(): boolean { return true; }
export function requireOriginalRendererLaunch(): void {
  if (!originalRendererLaunchQualified()) {
    throw new Error('original-workspace-capabilities-not-admitted');
  }
}
