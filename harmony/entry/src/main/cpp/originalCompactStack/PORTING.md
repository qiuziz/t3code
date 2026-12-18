# Original T3 compact Stack: candidate integration
Scope: two exact native Fabric names, `RNSStackHost` and `RNSStackScreen`. No application entry selector, shared pairing, platform alias, or release change is included.

## Integration for the isolated original React Native root
- After declaring the existing `rnoh_app` CMake target, add `include("${CMAKE_CURRENT_SOURCE_DIR}/originalCompactStack/OriginalCompactStack.cmake")` once. Compile this source target against the same RNOH toolchain as the app; an independently linked test .so is evidence only.
- In the candidate native `rnoh::PackageProvider::getPackages`, retain all existing packages and append `t3::harmony::makeOriginalCompactStackPackage(context)` after including `originalCompactStack/OriginalCompactStackPackage.h`. Do not also register legacy or a second copy of these two exact Fabric names. The package does not provide `RNSModule`.
- Only in the new original RN instance's `RNInstanceOptions.createRNPackages`, retain its existing packages and append `new OriginalCompactStackPackage(context)` imported from the sibling ArkTS directory. Do not add it to the shipping/older `FullRendererWindow` or pairing path.
- Keep the exact original Metro resolution and React Navigation children; do not use a synthetic root or an alias to the CPF legacy component names. Leave original-entry enablement gated while required native host families are missing.

## Behavior that is actually implemented by the candidate
- Real ArkUI Navigation / NavPathStack / NavDestination, with a single visible owner of each original React child NodeContent; exact Fabric parent/tag/key before attachment. No content is drawn by the separate RNOH-required mount anchor.
- Rejects headless hosts, forced appearance, native-frame-reporting screens, wrong parent/type and duplicate keys/tags. Stops before applying a partial path if a real Fabric child slot is unavailable. Preserves the unchanged prefix.
- Direct generated lifecycle events and non-native dismissal use a typed, screen-scoped relay. Programmatic dismiss is sent only after the actual native path has changed and the original screen is still tagged as detached. With the original v5 Header add-on, active header/system Back goes through the original React Navigation hardwareBackPress; no direct native pop, fake `isNativeDismiss:true` or interactive animation claim.

## Evidence and limits
Exact iOS pin 276d1ee5fa90b8f0d46ef42049aca2ce6325aa91, `react-native-screens` 5.0.0-t3.63 tar SHA-256 d9c7e9af11db8956559a7fee8b07cf7a478539a7d4fa73657e888c5cc70d3c2a (MIT). RNOH 0.86.1 library generator consumed the two original untouched `interfaceOnly` specs. React Native Codegen 0.86.3 and 0.88.1 normalized schemas match in full. The original fork supplies custom C++ for headless and reported frame state; the RN 0.86.3 compact specialization is not their iOS runtime implementation. There is no proof of full RN 0.88.1 native binary compatibility.

Offline SDK 26.0.0.105 built the standalone ArkTS HAR and strictly linked the ARM64 Fabric package against real RNOH .86.1 / RN .86.3 / Hermes libraries with undefined symbols forbidden. No HAP assembled, installed, or launched. Complete original Home→Thread still requires the registered real Tabs/outer NativeStack/V5 Header and Split pieces, further Original App dependencies, native gesture semantics, and device validation. No paired Desktop was accessed.

Reusable policy tests: `node --experimental-strip-types --test harmony/scripts/original-compact-stack/compact-stack-policy.test.mjs`. The C++ policy binary only validates its exact event classifier; it is not device proof.
