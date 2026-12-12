# Private owner bootstrap
The existing Notifications page includes an opt-in setup block only in private
pilot builds. Default constants are blank: ordinary builds do not show these
controls, read pilot secrets, or send requests. The private build must pin its
owner, environment, and dedicated HTTPS issuer; never use ordinary T3 pairing
or the official relay as the issuer. No issuer field is editable by the user.

1. In Notifications, use the existing notification permission row. Select
   **Copy remote push setup challenge** while unlocked with a screen PIN.
   The app-scoped secure AssetStore saves a CSPRNG installation ID and separate
   binder. The copied challenge contains only the binder hash and public
   binding. A separate secure alias holds the eventual grant.
2. The authenticated operator on TXY verifies the exact challenge binding, and
   calls the dedicated issuer's existing local-only approval method. No public
   issue route. Give the matching install its 43-character, five-minute ticket.
3. Paste the ticket in the masked field and select **Enable remote push**.
   An exact retry can recover a lost dormant response before expiry. The app
   never persists the ticket or binder in preferences; durable user choice is a
   Boolean keyed by the installation ID.
4. Startup or foreground checks status; neither automatically activates.
   Explicit Disable stores the off choice before idempotent revoke. Pending
   remote state holds fallback only for this exact environment.

No service auth bootstrap, production credentials, certified HAP, Huawei
device receipt or public deployment is supplied by this source-only slice.
