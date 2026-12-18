# Original T3 NativeStackView legacy envelope on Harmony

Additive and intentionally unregistered. This is the old ABI required **outside**
the v5 workspace stack. It is not an iOS reimplementation, a replacement React
screen, an alias for any new RNS component, or a modification to 0.2.2.

## Scope, pins, and activation

- T3 iOS 2.5 source `276d1ee5fa90b8f0d46ef42049aca2ce6325aa91`, tree
  `3c0d5a36f283d6c70b05e5fc8f5ddb1bc420040f`. Original react-native-screens
  5.0.0-t3.63 in-tree tar SHA256
  `d9c7e9af11db8956559a7fee8b07cf7a478539a7d4fa73657e888c5cc70d3c2a`.
  Use original pinned native-stack 7.21.0 patched `NativeStackView.native.tsx`
  with `presentationEnvelope`; its generic fallback is not this stack.
- Native ArkUI Navigation/NavPathStack/NavDestination, RNViewBase/ContentSlot
  and the system BackHandler boundary are narrowed from the verified CPFRN
  Harmony implementation (source commit and notices in THIRD-PARTY-LICENSES).
  No CPF JS package, copied legacy registry, unverified prebuilt, global
  appearance/status-bar write, fake surface or device operations.
- Include `OriginalLegacyEnvelope.cmake` after `rnoh_app` exists; add
  `t3::harmony::makeOriginalLegacyEnvelopePackage(context)` exactly once to the
  native PackageProvider for the new original React instance. In that same
  instance only add `new OriginalLegacyEnvelopePackage(context)` from the
  matching ArkTS directory. No dependencies on the other three source
  packages to compile; mounting the real Home scene depends on the actual
  workspace, Tabs and v5 stack/headers, safe area and App native modules.
- Apply `harmony/scripts/original-legacy-envelope/t3-screens-harmony-legacy-push.patch`
  in the original fork's package source only, after checking the preimage SHA256
  in the source test; use `git apply --unidiff-zero`. It changes one branch in the
  exact `src/legacy/components/Screen.tsx` (preimage SHA256 evidence is
  provided by the source test); do not patch `isNativePlatformSupported`
  globally. It selects actual RNSScreen only for `isNativeStack` on Harmony
  and does not activate standalone Screens, sheet imperative APIs or freeze.
- In the **new original App RN instance only**, after manual dual registrations
  are installed, set the scoped JS runtime's
  `globalThis.__t3OriginalLegacyStackAbi = 1` before loading the App (no hoisted
  static import of App before it). This flag is not a generic native capability
  check; do not set until the instance has the registration/requisite resolver.
  Never set in a native-only or old 0.2.2 renderer; no spoofed Platform.OS.
  A new runtime test must check the actual module selected by Metro and native
  package active; source tests here are not a device mount.

## Exact behavior

- RNSScreenStack/Screen/HeaderConfig/HeaderSubview registrations are generated
  from the pinned original legacy specs, not legacy CPF JS aliases. Normalized
  0.86.3/0.88.1 codegen schemas match (four components, 43/2/46/5 props).
  RNSScreen and both header types are interfaceOnly in the T3 fork; this
  implementation registers independent typed C++ descriptors. ArkTS generated
  HeaderConfig drops the duplicate direction declaration only: RNOH already
  inherits the unchanged raw direction field from ViewRawProps. No original
  event, prop or C++ schema changes result.
- The RootStack stable outer SceneView key is state-key:workspace. Original
  descriptor.route changes with visible inner Home or Thread, so screenId can
  legitimately change for the same surface. Native path lifetime is (stack
  owner, actual Fabric tag); same visible path never pops/recreates children
  when screenId changes. Only observed ordered React pushes/pops are reflected.
- Original `descriptor.render()` children stay in their original RN subtree
  under the single genuine ContentSlot in the owned NavDestination. The zero
  sized tag anchors RNOH requires never consume this slot or draw substitute
  scenes. An absent body, foreign tag, unsupported active presentation or
  unsupported visible header doesn't commit a new substitute route. The
  local original HeaderConfig hidden flag is respected; Home's mandatory
  base is a push with hidden header and no extra chrome.
- A visible plain push can use the native compact text title, measured Header
  height and header Back button. It forwards the canonical onHeaderBackButtonClicked
  event to exact RNSScreen; original React navigation dispatches the targeted
  POP, retaining preventRemove. ArkUI system Back goes through the normal
  RNOH hardwareBackPress, never a second local POP or fabricated dismissed.
  This does not make Back in other nested native stacks verified.
- The body area is reported to the own tag's Fabric shadow state via RNOH
  NAPI. Wrong/missing/out-of-order or zero geometry does not become an
  appear/finish receipt. Header state is derived from the exact descriptor.
- Explicitly not supported here: modal/page/form/transparent sheets, visible
  native header subviews or native button/menu items (ABI shells are present
  only for the original hidden metadata), custom search, large/translucent/
  UIKit-style chrome, RTL native title, native interactive gestures, native
  animation parity, iOS-specific safe area and screen/nav-bar settings, or the
  whole Original App mounted. A JS custom header that is already part of the
  declared scene remains that same subtree; v5 HeaderConfig/HeaderItem,
  optional platform Dock and the untouched underlying route graph are separate.
- Do not infer RN 0.88 binary compatibility from the matching JS codegen types.
  This adapter's compiled C++ and ArkTS/runtime declarations were checked with
  RNOH 0.86.1, RN 0.86.3, DevEco SDK 26.0.0.105 (min API 13).

## Reproduce

`node harmony/scripts/original-legacy-envelope/legacy-envelope.test.mjs <exact fixture directory> <verified Node deps>`
requires the original source filenames in the test and the frozen dependency
closure. Direct invocation with the same positional arguments also works.
The controlled JS tests exercise untouched original JSX functions and
callbacks with hook/child renderer boundaries, not an actual RN native
reconciliation or on-device mount. C++ policy test uses the locally available
clang++ standard library and the exact source header. No device, installed
app, signing or publication is involved.
