# Original v5 workspace HeaderConfig + HeaderItem on Harmony

This is a source delta on the exact original-compact-stack-rnoh.patch
(`229bbc5af7d8b65270f916d81c01f7efc38c6bcee9ff105852b6393909ce5bc3`,
base tree `f4e12e48ab446eb8b1f93d1a8dd514a18e010144`). It does not change
the original iOS App, tabs, Split, the previous outer Legacy Envelope, current
ordinary renderer, package id, devices, Desktop pairing or delivery.

## Exact required registration

- This is the **v5 inner** ABI, not legacy HeaderConfig and not an alias for the
  vendor Harmony Screens package. `RNSStackHeaderConfigIOS`, `RNSStackHeaderItemIOS`,
  and `RNSStackHeaderItemSpacerIOS` are the pinned real names in T3 iOS 2.5
  commit `276d1ee5fa90b8f0d46ef42049aca2ce6325aa91` and the in-tree
  react-native-screens 5.0.0-t3.63 tar
  `d9c7e9af11db8956559a7fee8b07cf7a478539a7d4fa73657e888c5cc70d3c2a`.
- In the same separately gated original instance as the existing Compact
  factory, include `OriginalWorkspaceHeader.cmake` after `rnoh_app` exists;
  append `t3::harmony::makeOriginalWorkspaceHeaderPackage(context)` once,
  keep the Compact and Legacy/Tabs/Split native registrations. Add
  `new OriginalWorkspaceHeaderPackage(context)` to that instance's
  `createRNPackages` alongside `new OriginalCompactStackPackage(context)`.
  No active defaults changed.
- Inside the **verified private original fork copy** used only by the original
  App bundle, install the single file `fork-overlay/StackHeaderConfig.harmony.tsx`
  at `src/components/stack/header/StackHeaderConfig.harmony.tsx`.
  The default generic file is an empty View, not the original header.
  This narrowly selects the untouched pinned original `.ios.tsx` React
  serializer against the real native names above, only for Metro Harmony.
  Do not overwrite other platforms, alias a generic view or spoof Platform.OS.
  Source tests do not assert that Metro/Original App actually loaded it.
- Exact three schemas from codegen 0.86.3 and 0.88.1 are byte-identical
  (20/15/3 native props). The header and item are the original interfaceOnly
  definitions; the Harmony C++ package provides concrete typed descriptors.
  In generated ArkTS, drop only duplicate width on Spacer: same raw field is
  already inherited from RNOH ViewRawProps. We accept a finite numeric original
  fixed width, not a View percentage, and keep original C++ ABI untouched.

## Actual behavior and limits

- The mounted original RNSStackScreen retains its own React scene slot.
  The real HeaderConfig descriptor is a second, scoped metadata child of that
  exact owner/screen. Its original leading/title/subtitle/trailing React
  descendants keep the same item tag, NodeContent, React state and callbacks;
  ArkUI renders those **existing** children via the matching ContentSlot.
  If a custom title/subtitle has no ready slot it is not replaced with a
  synthesized plain title. No observer reads other screen/header trees.
- Display plain native text title/subtitle and original state for labeled
  simple buttons. Only a live exact item tagged with respondsToOnPress and
  not disabled gets its canonical direct onHeaderItemPress. A custom child
  handles its own events; never make that item into a second native press
  target. Fixed spacer plus clipped native scrolling on narrow sides keeps
  a parent-local width budget, never infers a hinge or uses whole-device width
  for a narrow column. Flexible spacing is currently zero in the strips, not
  claimed as iOS spacing parity. Unsupported glyph-only, SearchBar, menu,
  toolbar/largeSubtitle and similar slots are not replaced with fake buttons.
- Header hidden suppresses native chrome but not the real React scene.
  Transparent applies real transparency only, no fake UIKit glass.
  Original appearance colors/sizes are used when supplied. An opaque
  measured header reserves its actual row height from the body's measured
  viewport; the tag-bound monotonic native state lays out original React
  children in that viewport. Typography, safe-area and visual parity
  on a Pura/iOS are not claimed.
- Back requires a visible/current owned native screen, original header
  not hidden, original backButtonHidden false and a genuine previous local
  path for header action. It uses the original React Navigation
  hardwareBackPress at the destination (same standard BackHandler hook),
  not direct ArkUI pop plus an emitted dismiss, and drops a stale detached
  route. The existing exact JS detach is still the only action that
  changes the local native stack. Do not infer a previous local route for
  the first right-hand Split detail, or parity for gestures/back menus.
  Device hardware events, true focused tabs, both physical widths and
  real navigation no-write acceptance must be verified separately.
- Search/toolbar/Dock/full native menus, SF Symbols parity, Header
  minimization/large title/scroll edge and glass, sheets, true hinge &
  advanced/headless workspace, original App boot and release are **not**
  demonstrated. No full HAP or device run here.
