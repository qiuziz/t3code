# Original Expo SidebarTabBar on Harmony (original workspace Dock)

The iOS 2.5 source `276d1ee5fa90b8f0d46ef42049aca2ce6325aa91`,
tree `3c0d5a36f283d6c70b05e5fc8f5ddb1bc420040f`, has the original
`requireNativeView("T3NativeControls", "SidebarTabBar")` at import time.
This is that real call boundary, **not** the separate screens Tabs accessory.
This additive patch has no dependency on, selection for, or behavioral change
to the ordinary 0.2.2 app, the other original native ports, or iOS/Android.

## Register the precise boundary

- In only the new original RNOH instance, include `OriginalSidebarDock.cmake`
  after `rnoh_app` is created; add
  `t3::harmony::makeOriginalSidebarDockPackage(context)` to its native
  package provider and `new OriginalSidebarDockPackage(context)` to the same
  original ArkTS instance. Package both in-tree PNGs into its ordinary app
  resources. Do not register a second copy of the same native component.
- The actual resolved Metro Expo is 58.0.26, Expo Modules Core 58.1.0;
  original `expo.requireNativeView` exports the real `requireNativeViewManager`.
  Its no-app-suffix native name is
  `ViewManagerAdapter_T3NativeControls_SidebarTabBar`.
  `prepare-original-sidebar-expo.mjs` checks the exact actual source AND
  build JS bytes, emits only the two Harmony-specific overlays to a separate
  private directory, and never writes to the package it reads. Put/resolve
  each overlay under the corresponding verified original Expo Modules Core
  source/build location in the isolated original Metro candidate. The
  gate is `globalThis.__t3OriginalSidebarDockAbi = 1` in the original
  Harmony JS runtime, installed **before** the first Dock import and **only**
  after both native registrations are ready. No OS/version spoofing.
- This is a narrow adapter to the original Expo view reader, not a full
  Expo Module/TurboModule provider. The original wrapper, refs, ARIA and
  native view cache are unchanged. The new static config only applies to
  this exact module/view, Harmony, enabled original instance, and empty
  `__expo_app_identifier__` (no suffix is silently stripped). Other views,
  other modules, original platforms and existing identifier realms still
  take the unmodified original JS resolution.
- Full Expo core bootstrap, unrelated T3NativeControls methods, original
  app providers and the platform Dock selection in the complete App are
  separate. The original `WorkspaceTabDock.ios.tsx` and its condition/hooks
  were not changed. Do not turn a source-probe or loaded component into a
  claim that original Home mounted or that `expo` is fully provided.

## Actual control

- Same six fields as the pinned Swift export: ordered tabs, controlled
  selectedTab, selectedColor, appearance, showsCompose, compact. Known ids
  match the Swift prepared items; removed/unknown/stale ids never navigate.
  The independent Compose action honors both regular and compact spacing
  (76/64 VP reserved, as in original Swift). No arbitrary new command.
- Plain real ArkUI Button controls, not a custom draw of UIKit. Native
  selection emits the original exact `{tab}` event, Compose emits its
  empty event; original React callbacks own navigation and compose. The
  native control never performs them itself or speculates on selected state.
  Visible a11y controls are labeled with the original Swift labels and
  have single-selection state. Compact overflow uses a native scrolling
  strip, not a recreation of Apple glass, magnification or gestures.
- Same original PR and Issue media byte-for-byte from the original
  NativeControls @3x resources (72x72). They are tinted in native Image,
  retaining the original bitmap alpha. For Apple SF symbols, use actual
  published Harmony system resources: message/message_fill (chat),
  arrow_triangle_merge (workflow), histogram (usage), gearshape (settings),
  square_and_pencil (compose); no copied Apple glyphs. These are
  platform equivalents, not an assertion of icon pixel parity.
- Leave the original React View's frame/placement intact; reserve only
  the overlapping portion of the actual same-window RNOH safe bottom
  avoidance. Compare SDK FrameNode window coordinates and RNOH window
  height at its effective scale; when already above bottom area, reserve
  zero. Invalid geometry does not pretend to render controls. Resource
  appearance colors remain local; never change system bars/settings.
- Verified official references:
  [OpenHarmony 5.0.1 native symbols](https://github.com/openharmony/global_system_resources/blob/OpenHarmony-5.0.1-Release/systemres/main/resources/base/element/symbol.json),
  [FrameNode window coordinates](https://developer.huawei.com/consumer/en/doc/harmonyos-references-V13/js-apis-arkui-framenode-V13),
  [Image tinting with normalized color filter](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/arkts-implementing-image-filters/).

## Evidence boundary

Expo Core's exact original source and built JS are tested with the untouched
WorkspaceTabDock JSX and original navigation-tab-order functions using a
controlled Registry stub at the native mount boundary. The narrowed derived
codegen contract matches 0.86.3/0.88.1 for six props/two direct events, no
commands, and the SDK artifact compiles/links on real RNOH 0.86.1/RN 0.86.3.
No actual Expo App startup, device touch, original iOS/Harmony visual parity,
HAP, sharing or release is asserted.
