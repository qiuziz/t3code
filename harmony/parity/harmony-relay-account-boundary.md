# Harmony T3 Connect enrollment: first-pass boundary

No live account sign-in, relay enrollment or AGC delivery is enabled by this
patch. The native protocol and RCP adapter are not connected to any app
entry point while the account provider and native RCP validation are pending.

| Boundary | iOS 2.5.0 / relay contract | Harmony state |
| --- | --- | --- |
| Account | CloudAuthProvider uses Clerk Expo with securely cached session and the configured relay JWT template/audience. | PairingAuth only exchanges Desktop-issued environment bootstrap tokens at /oauth/token. Not a relay identity. |
| OAuth callback | Native hosted flow requires an allowed callback and SDK-managed session completion; callback handoff is not a Clerk relay bearer. | Only t3code://pair is configured. No verified Harmony application link, registered callback, or supported native provider was found. |
| DPoP | The public t3-mobile client exchanges a Clerk JWT at /v1/client/dpop-token. For device registration it requests only mobile:registration. | Dedicated account-key gate and actual signatures tested offline. Desktop DpopSigner key and Preference-backed credential are not acceptable substitutes; existing key import is not cold-start safe. |
| Request | POST /v1/mobile/devices with DPoP authorization, same ES256 key and ath. | Offline request fixture succeeds. Production transport must use the installed/pinned HTTPS origin, not a pairing link, and refuse redirects before any credential is forwarded. |
| AGC | Successful enrollment is not delivery. AGC requires the app's token, system notification permission and configured relay sender. | Token acquisition and AGC mock exist; system and actual sender delivery unverified. Remote Huawei PROGRESS Live View is not implied. |

Next actionable step: coordinate a **test** Clerk tenant/native callback and
relay audience/template for the Harmony app with the service owner. Verify
a supported browser-based sign-in completion with state and PKCE or platform's
equivalent, securely obtain the short-lived relay JWT (never send tokens to
chat), and use a distinct persistent app-owned P-256 signing key via HUKS +
secure credential storage. Bind a session generation to account changes before
enrollment, authenticate to the pinned relay, then verify registration,
sign-out revocation, reconnect and foreground/background delivery in that
isolated test setup before considering a live rollout. Do not add a callback
or infer a hosted sign-in contract from the existing Desktop pairing URI.

Check with 'node --test harmony/scripts/test-harmony-relay-registration.mjs'.


## RCP adapter verification

The isolated transport only accepts the configured canonical HTTPS origin and
the exact stock exchange/registration POST paths, or stock DELETE with a
single literal installation segment. It uses one RCP session per request,
with native certificate validation and
`autoRedirect: false` set before sending. Deadline, required header and
response-size checks fail closed and don't retain error or response detail.
No URL derives from a pairing link, request data, redirect or QR code.

Validation so far: Node protocol + RCP-configuration mocks and strict
TypeScript against the installed DevEco SDK type declarations. This does not
prove native runtime behavior. Before wiring the adapter to a credential
provider, run the same adapter with synthetic data against two approved,
isolated HTTPS test origins: A should return 307 and then 308 with a target
at B. Assert exactly one request at A and zero at B on each attempt, after
allowing a delayed follow, and reject a synthetic invalid-certificate endpoint.
Confirm an ordinary 200 response at A still decodes. Use no production tokens
or certificate overrides. Include a DELETE redirect attempt to validate the
same no-follow behavior for opt-out.

The opt-out protocol has its own offline-tested DELETE seam. Persist only the
enrollment's owner-session generation and installation identity in the app's
secure state; call deletion with that still-current account before clearing its
proof key, under the same origin and no-redirect policy. Never attempt deletion
as a different account. A failed or ambiguous cleanup is not confirmed disabled.
Keep enrollment gated off while the account/session and configured relay are
unverified. Do not label Push Kit's local token state as remote registration.
