# ASTRA API integration

The app's existing `LicenseManager` now uses the supplied ASTRA/M3SB SDK protocol:

- Signature v3 request headers for `/api/sdk/verify` and `/api/sdk/check`
- Keychain-persistent device binding
- Response Signature v4 verification with the supplied public-key set
- Server-controlled expiry, package status, injection policy, and heartbeat

The current SwiftUI activation screen remains the single user-facing gate. The package token and HMAC key are read from `Info.plist` using the `M3SBAPI*` keys required by the SDK. Because an iOS app bundle is user-readable after installation, an HMAC key shipped in `Info.plist` must be treated as a signing credential rather than a secret. For stronger protection, move request signing to a server-side broker and rotate this key if it has been exposed.

The package-specific JSON from the SDK archive is intentionally not copied into the repository because it contains credentials.
