# Dedicated enrollment transport fixture, not a second production flow

The stock relay and test pilot share the existing RCP session mechanics
(default certificate validation, disable redirects before sending, bounded
timeouts, no response error detail). Their paths, credentials and configured
origins remain separate. Pilot doesn't add an app entry point or touch
Notifications settings. If upstream Harmony support becomes available, prefer
the existing relay flow and discard the pilot transport.

The pilot takes a separate build-verified issuer and rejects the configured
official relay origin. A fixture must approve a single literal owner,
environment and installation and present a fresh dedicated ticket and binder.
The wire only marshals exact pilot register/revoke requests; it has no stock
relay JWT, Desktop pairing token, login callback, issuer URL discovery,
outbound notifications, or event-reference resolution. Unknown outcomes
(including redirect and malformed success) do not represent enrollment or
revocation and are not retried automatically.

Synthetic fixtures:
```sh
T3_PILOT_FIXTURE_SOURCE=/path/to/isolated/python-issuer \
 node --test harmony/scripts/test-harmony-{relay-registration,relay-pinned-transport,pilot-enrollment-wire}.mjs
```
Without that env var the 15 pure Node cases run and loopback integration is
explicitly skipped. With it, the Python loopback-only issuer is started and
stopped within the final test using ephemeral socket and in-memory SQLite.
The JavaScript RCP mock asserts the dedicated HTTPS origin and translates
only the test request internally to loopback. Actual native TLS, two-origin
307/308 protection, ArkTS package, secure storage and push are not proved.

Before a real trial, complete authenticated operator issuance; native secure
proof generation and storage scoped to exact active owner/env/install;
loss/reinstall handling; and revocation/reconciliation for an authorized
registration whose successful response is lost or lands after account or
opt-in changes. A copied symmetric binder is not a non-exportable HUKS proof;
prefer challenge signing if clone resistance is required. Do not connect the
loopback server to a native build or real credentials. Confirm send-side
authority and target isolation separately.

## AssetStore at rest (unwired)

Only the dedicated binder/grant pair and exact encrypted binding go into one
AssetStore secret; the alias is fixed and the one auxiliary value is a digest
of the full high-entropy record for exact-match removal, not a credential.
This pilot does not ask for persistent storage permission: the default
nonpersistent asset is not retained across uninstall. Settings mode is
foreground-only and checks the tag values returned by AssetStore:
DEVICE_UNLOCKED, REQUIRE_PASSWORD_SET=true, SYNC_TYPE=NEVER, and default
IS_PERSISTENT=false. DEVICE_UNLOCKED alone would degrade to powered-on on a
passwordless test phone. The adapter intentionally fails closed on that
device, locked/unavailable AssetStore, absent security metadata, conflicting
scope, or duplicate records. No fallback to preferences or unauthenticated
metadata. Does not claim to securely zero JavaScript strings.

References: [exact API 13 add contract](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V13/asset-js-add-V13/),
[API 13 declarations](https://developer.huawei.com/consumer/en/doc/harmonyos-references-V13/js-apis-asset-V13/),
[delete filter and alias contract](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V5/asset-js-remove-V5/),
[app identity and uninstall lifecycle](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/asset-store-kit-overview/).

Still require native unlocked readback to prove SDK returns the exact default
metadata, lock/relaunch test, reinstall and synthetic exact-tag deletion on an
authorized password-protected disposable profile. A distinct authenticated
issuer must compensate for a grant whose successful registration was never
securely saved. The secure store is not a proof of native HUKS key possession
and cannot revoke a server registration itself. Never drop the local grant
just because a network revocation timed out; only clear this exact record after
the future owner-scoped reconciliation confirms revocation.
