# Isolated Harmony Notifications coordinator

This tested component takes one exact owner/environment/install/issuer, the
dedicated EnrollmentWire, AssetStore and a read-only OS permission port. It is
not hooked into Settings yet: a verified owner bootstrap and durable user
choice, live issuer, signed app and device receipts remain separate gates.
Do not substitute an official JWT, Desktop pairing credential or Preferences
secret storage.

The dedicated pilot must pair with the staged server protocol introduced in
9d34903249: register produces a dormant install, activate is a separate bound
request, status is authenticated and revoke tombstones are idempotent. No legacy
endpoint with immediately sendable registration may be plugged into this
coordinator.

- Check current OS permission before sending and before/after activation.
  Store and verify the exact pair in AssetStore first. Hold legacy local
  delivery for this exact binding **before** sending activate.
- A lost register reply is still dormant; an explicit identical request can
  recover the grant. Do not persist the ticket or silently retry. A different
  ticket cannot overwrite pending state.
- Activate/revoke ambiguity holds local for the exact binding until an
  authenticated remote result. Status active can restore readiness only
  against exact secure storage. A staged status could race an earlier
  activation, so reconcile revokes; only an exact revoke ACK or authenticated
  revoked status restores local. No client timeout/403 is expiry proof.
- Startup initially holds exact local fallback. Reconcile with the user's
  durable explicit choice; it never auto-activates. Exact missing secure
  state permits local (activation requires prior durable save); unavailable
  state does not. Another binding's local behavior is untouched.
- Explicit disable wins race against enrollment and invalidates readiness
  immediately; an OS off change calls the same method. Error handling neither
  logs nor discards a credential before exact revocation.

The test fixture performs genuine ephemeral Python loopback calls to that
staged server via mocked RCP SDK, drops a response after each of register,
activate and revoke commits, asserts the local hold across two coordinator
restarts, then confirms authenticated tombstone cleanup. Native TLS, live
Huawei, OS UI wiring and delivery itself are not demonstrated.
