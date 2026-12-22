# Release notes

## 0.6.3

### Upgrading from 0.6.1

- Use Kotlin 2.3.0 or later for Android-only projects and 2.4.0 or later for Kotlin Multiplatform.
- **Breaking changes.** Handle a missing `Disclosure.claimName`, call `sign` asynchronously and switch
  both proximity sessions from `events` to `state`. OpenID4VP link and QR verifiers must use HTTPS and a signed
  `x509_san_dns` or `x509_hash` request. See the migration steps below.

### SD-JWT disclosure and presentation changes

- **Breaking change.** `Disclosure.claimName` is now nullable. An object property has a name, while
  an array element has only a salt and a value. The wallet can now load credentials that disclose
  objects or arrays within an array, such as verification evidence.
- `disclosableClaimNames` lists top-level claims that have disclosures, including arrays with
  individually disclosable elements. Passing a name to `createPresentation` selects the whole
  top-level claim, including its subclaims. An unavailable name causes an error.
- OpenID4VP and Digital Credentials API presentations follow the full DCQL path. Selecting a nested
  field includes the disclosures needed to reach it and excludes separately disclosable siblings. In Kotlin,
  `ClaimQuery.pathPointer` preserves JSON strings, integer indices and `null` wildcards.
  The existing `path` property remains a list of strings for display.
- A fixed array index must still point to the same element after disclosure. If omitting an earlier
  element would shift the index, the wallet tries the next requested claim set or declines the match.
- The Compose sheet, iOS example and Android Digital Credentials API show the SD-JWT fields that
  travel with the requested values. Custom consent screens should show both `requested` and
  `additional` from [`DisclosedCredential.sdJwtDisclosurePreview`](features/digital-credentials-api.md#request-handling)
  for the current selection before sharing.
- The wallet removes unresolved array markers before matching. It rejects misplaced, repeated and
  unreferenced disclosures. Credential deserialization logs omit exception messages that could
  contain personal data.
- **Breaking change.** Before storage, the wallet requires an issuer signature with a protected `x5c`
  chain and `ES256` or `ES384`. Issuers that supply only a key ID or a JWKS endpoint must include the
  signing certificate. A rejected credential returns `invalid_credential` in the issuance summary.
- `getVerificationSummary()` checks the signature and expiry of stored SD-JWT credentials.
  A successful signature check leaves issuer trust `INDETERMINATE`. Existing credentials without
  `x5c` remain readable. See [SD-JWT VC verification](features/credential-status.md#sd-jwt-vc-verification).

### Face verification now supports Portrait Match and Proof of Presence

- **Behavior change for apps upgrading the SDK.** On platforms that support portrait offers,
  `Wallet.addFaceVerification` now returns `null` in `VerificationEvent.Completed.offer`, even if
  there are no portrait offers. This also affects `LegacyCredential.IdentityCredential.Mrtd.verifyFace`
  and the bundled face verification screen. Apps that use the `face_verified` or `face_present`
  credential should handle `portraitOffers`. The platform still returns the usual face claims.
- The wallet links the most recently signed usable Photo ID with a matching document MRZ,
  portrait source digest and wallet signing key. It prefers a currently valid copy and allows
  60 seconds of clock skew as a fallback. The link includes the original issuer authentication
  data and signed items from `com.iproov.identity.1`. A failed lookup leaves the face check available.
- `portraitOffers` can contain a Portrait Match and, during re-verification, a short-lived Proof
  of Presence. The user chooses which offers to accept. Resolve one at a time using `resolve()`.
  Either credential may include a face image in `validation_frame`.
- The bundled `SelectiveDisclosureProvider` does not forward these offers. To receive them, call
  `Wallet.addFaceVerification` directly with the login request.
- `Wallet.getSourcePhotoId` finds the original Photo ID's metadata if the wallet still holds it.
  Direct calls to `IdentityPlatformInterface.initFace` and `verifyFace`, as well as
  `Wallet.addDocumentWithReference`, retain their previous behavior. See
  [Portrait Match and Proof of Presence](../README.MD#portrait-match-and-proof-of-presence).

### OID4VCI offer handling

- If you use `OID4VCIClient` directly, pass the original offer from `resolveOffer()` to the same
  client for issuance. A copied or restored offer fails with `invalid_state`. If you lose the
  offer or client, resolve the original URI or JSON again while the offer is valid.
- Each authorization request allows one code exchange. If the exchange fails, call
  `prepareAuthorizationRequest()` again and repeat browser authorization. If you use `Wallet`,
  call `authorize()` again while the offer is valid.

### Breaking: stricter OpenID4VP link and QR requests

`Wallet.getPresentationRequest` now refuses requests it used to accept. The Digital Credentials API is unchanged.

- A Request Object that contains `transaction_data` throws `OID4VPError.InvalidAuthorizationRequest`, even if the value
  is empty or `null`. The SDK does not support transaction data, so the user could have shared credentials without
  seeing the transaction (OpenID4VP 1.0 §8.4). Verifiers must leave the parameter out.
- `request_uri` must be an absolute HTTPS URL. Anything else throws `OID4VPError.InvalidAuthorizationRequestDescriptor`
  before the wallet contacts the verifier. Test verifiers served over HTTP need TLS.
- `response_uri` must also be an absolute HTTPS URL for `direct_post` and `direct_post.jwt`, so credentials are never sent
  unencrypted. Anything else throws `OID4VPError.InvalidAuthorizationRequest`.
- `request_uri_method` must be exactly `get` or `post`, and needs a `request_uri`. Values such as `GET`, `POST` or `put`
  throw `OID4VPError.InvalidAuthorizationRequestDescriptor`. An omitted or empty value still means `get`.

### Verifiers are told why a link or QR request was refused

- When a `direct_post` or `direct_post.jwt` request has a trusted signature and an HTTPS `response_uri`, the wallet now
  posts `invalid_request` if `redirect_uri` is also present, or `invalid_transaction_data` if `transaction_data` is an
  array of strings or `null`. The error includes `state` and is encrypted for `direct_post.jwt` when the verifier offers
  a usable key. It never contains credentials.
- `getPresentationRequest` still throws `OID4VPError.InvalidAuthorizationRequest`, whether or not the error is delivered.
  It can take up to 30 seconds longer to throw if the verifier doesn't answer.

### Breaking: link and QR requests from pre-registered verifiers are refused

- `Wallet.getPresentationRequest` used to accept any `client_id` without a recognised prefix, such as `bank-verifier`,
  unsigned and with any `response_uri`, so anyone could ask for credentials under a name of their choosing. It now
  throws `OID4VPError.InvalidAuthorizationRequestDescriptor` before contacting the verifier: a pre-registered client
  must be known to the wallet in advance (OpenID4VP 1.0 §5.9.2), and the SDK has no registry of them. No
  `TrustConfiguration` setting turns this off. The Digital Credentials API is unchanged.
- Such a verifier must move to an `x509_san_dns` or `x509_hash` `client_id` and sign its requests. For a private or
  test CA, add its root to `TrustConfiguration.verifierTrust`.
- The wallet no longer lists `pre-registered` in `client_id_prefixes_supported`. The `PRE_REGISTERED`
  enum entry is deprecated and remains available for existing apps.

### Breaking: signing keys sign asynchronously

- `KeyPair.sign` is now `suspend`, and Swift `WalletSigningKey.sign` is now `async throws`, so a
  bring-your-own
  signing key can call a remote HSM or signing service, wait for user authentication, or use
  external hardware
  such as an NFC token without blocking a thread. The rest of the key (`getJwk`, `getPublicKey`,
  `getKeyAttestationEvidence`, `reset`) and `KeyPairFactory` stay synchronous, so a remote key's
  public key and any
  attestation evidence must be fetched before the wallet is created.
- Kotlin implementations of `KeyPair` must add `suspend` to `sign`. Java cannot implement `KeyPair`
  any more,
  because `sign` now takes a `Continuation`. Swift implementations need no change: a synchronous
  `sign` still
  satisfies the protocol, and only code that calls `sign` directly needs `await`.
- These public functions are now `suspend`, so Kotlin callers must call them from a coroutine:
  `KeyPair.signRs`,
  `DeviceResponse.build`, `buildForDCApi`, `buildForOpenID4VPDCApi`, `buildForProximity` and
  `buildWithSessionTranscript`, the three `buildDeviceAuthentication` overloads, `Jwt.create`,
  `SdJwt.createPresentation`, `SdJwtVcCredential.createPresentation` and
  `VPTokenFactory.buildForDCApi`.
  `Jwt.create` and both `createPresentation` functions now take `suspend` lambdas.
- The SDK puts no time limit on `sign`. Proximity readers and the iOS Digital Credentials API
  extension have their
  own timeouts, so a slow key needs its own timeout. A Swift `sign` already running is not
  cancelled when the wallet call is cancelled. During iOS OID4VCI issuance, signing and issuance
  can continue; only delivery of the final result to the cancelled caller is suppressed.
- The SDK's own device-bound keys sign as before, on the calling thread.

### Breaking: proximity presentation reports a `state` instead of `events`

- `ProximityPresentationSession.events` is replaced by `state`, and `ProximityPresentationEvent` is
  renamed
  `ProximityPresentationState`. In Kotlin, `state` is a `StateFlow`: it always holds the current
  step and `collect`
  never completes, so stop collecting once `isFinal` is true. In Swift, `session.state` completes
  after the final
  state, as `events` did.
- The session starts when `startProximityPresentation` returns, not when it is collected. Collecting
  again does not
  start a new session, and cancelling the collecting coroutine no longer stops it: call `close()` to
  end it, for
  example when the user leaves the screen.
- `Disconnected` is now `Disconnected(responseSent)`. `PresentationSent` is no longer where a
  successful presentation
  ends: wait for `Disconnected(responseSent = true)`, which follows once the reader ends the
  session. A reader error
  status (10 or 11) after the response ends with `Failure`.
- `Failure` has a `reason`: `Timeout`, `BleConnectionFailed`, `ConnectionLost`, `ReaderNotTrusted`,
  `ReaderError`,
  `SendFailed`, `Closed` or `Unknown` (Swift: `.timeout`, `.bleconnectionfailed`, …). `Closed` is
  the app's own
  `close()`, e.g. when the user declines.
- `Engagement.Nfc.Engaging` is removed; it was never emitted. QR sessions don't emit `Connecting`:
  they stay at
  `Engagement.Qr.Ready` until `Connected`.

### Breaking: proximity retrieval reports a `state` instead of `events`

- `ProximityRetrievalSession.events` is replaced by `state`, and `ProximityRetrievalEvent` is renamed `ProximityRetrievalState`. In Kotlin, `state` is a `StateFlow`: stop collecting once `isFinal` is true. In Swift, `session.state` completes after the final state, as `events` did.
- The session starts when `startProximityRetrieval` returns, not when it is collected. Collecting again does not restart it, and cancelling the collector no longer stops it: call `close()` to end it, for example when the user leaves the screen.
- `Error(message, cause, reason)` is now `Failure(error, cause, reason, documentErrors)`. On `NothingDisclosed`, `documentErrors` holds the holder's per-document error codes.
- Closing now ends with `Failure` and reason `Closed` (was `Error` with `Unknown`), unless the response was already verified, in which case the state stays `Completed`. `close()` returns within 10 seconds even if the BLE transport is stuck.
- New `ProximityErrorReason` values: `Closed`, `InvalidEngagement` (the QR or NFC engagement can't be decoded), `NoCommonBleMode` (the holder offers no BLE mode this reader allows) and `BluetoothUnavailable`. Kotlin: a `when` without an `else` no longer compiles.
- New first state `Engagement.Starting`. On Android the NFC handover now runs inside the session and emits `Engagement.Nfc.ReadingTag`, so a bad tag ends with `Failure` instead of throwing from `startProximityRetrieval(tag)`.
- `startProximityRetrieval` throws if `requestedDocuments` is empty.

### Added: `ProximityConfig.Reader.bleConnectTimeout`

- How long the reader waits for the BLE connection to the holder, 10 seconds by default. Swift: `bleConnectTimeoutSeconds`.

### Fixed: proximity reader follows the ISO 18013-5 session status rules

- The reader sends status 10 when the holder's response can't be decrypted, and 11 when the SessionData or the decrypted response isn't valid CBOR. Both end with `PresenterError`.
- When the holder has already ended the session (BLE End, an error status, or status 20 sent with its response), the reader no longer sends a termination back (§11.3.4). Otherwise it sends status 20.
- The ephemeral session keys and the reader-authentication key are released when the session ends (§9.1.1.4). On Android the NFC `IsoDep` is closed even if the handover fails or is cancelled.

### Changed: a document whose mDL is held is refused before the chip is read

- `withMrtd` and `withNfcServiceRead` threw `CredentialAlreadyExistsException` only after `verify/doc` had
  succeeded, so the read was used up and the holder had to read the passport again. The same happened when an earlier
  offer for the document was never accepted, because the claims are stored before the offer is accepted.
- `addDocumentWithMrz` and `addDocumentWithFields` now throw `CredentialAlreadyExistsException` **before** any
  request, while the wallet holds an unexpired mDL issued from that document. No reader token is minted and nothing
  is spent. The match uses the mDL's `document_number`, `birth_date` and `expiry_date`, and nothing new is stored. It
  applies whatever `addLegacyCredential` is set to. A login re-verification is not refused.
- The exception's new `source` property (Swift: `source`) is the held mDL's `CredentialMetadata.uuid`. To renew, pass
  that credential to `deleteCredential(metadata)`, then add the document again. An expired mDL doesn't block renewal.
  In Swift, read it from `(error as NSError).kotlinException as? CredentialAlreadyExistsException`.
- If no such mDL is held (the first time, after an abandoned or failed offer, or after deleting it), the document is
  added and any legacy claims held from it are replaced instead of refused. If the wallet's credentials can't be read
  for the check, the read continues. With logging enabled, the SDK records the error type and omits stored data.
- Catch `CredentialAlreadyExistsException` on `addDocument…`; `withMrtd` and `withNfcServiceRead` no longer throw it.
- Not refused, and replaced after the read instead: an mDL without those three fields, and a document number longer
  than 9 characters (some ID cards), whose BAC key the mDL can't rebuild.

### Docs: NFC-service read sample, date format and `delete()`

- The README's NFC-service read samples now match the NFC reader SDK: `.bacKey(_:)` in Swift, a non-optional
  `completionCode`, and a thrown error for a failed read. Treat the token as spent after any failed read, and
  check NFC availability before `addDocument…`.
- `addDocumentWithFields` documents its dates as YYMMDD. They were wrongly described as DDMMYY.
- The README now says that `delete()` on a registered wallet wipes it even when the server revoke fails, and that a
  failed revoke is logged, not thrown.
  
### Fixed: `delete()` and `destroy()` threw after wiping an iOS wallet without DC API set up

- On iOS without a keychain access group (`digitalCredentialsStatus()` is `NOT_CONFIGURED`), `delete()` and
  `destroy()` wiped the wallet and then threw `DCApiRegistrationException`, contrary to the 0.6.0 notes, and
  `deleteCredential` logged "DC-API unregistration failed" at ERROR. Both now complete quietly. A registration store
  iOS refuses to the app counts as empty, and registrations left by an earlier build that shared keys are still
  cleared on `destroy()`.
- `unregisterCredentialFromDCApi` is a no-op when DC API is unavailable or the user has not allowed the app,
  instead of throwing Apple's "RegistrationError error 2".
  
### Fixed: iOS DC API registration errors name the cause

- iOS DC API registration, read and removal failures report the cause the SDK identified (missing entitlement,
  doctype refused, already registered under another doctype) instead of Apple's "RegistrationError error N".
- Registering a credential iOS already holds under the same doctype, for example from a second `Wallet`, succeeds.
- `unregisterCredentialFromDCApi` for a credential iOS does not hold is a no-op.

### Changed: certificates with unsupported critical extensions are no longer trusted

- Reader authentication under `ReaderTrustPolicy` (proximity, and the iOS Digital Credentials API) now reports
  `ReaderAuth.Untrusted` for a reader chain whose leaf or intermediate CA carries a critical X.509 extension the
  wallet does not process (RFC 5280 §4.2 and §6.1, ISO 18013-5 §9.3.3). keyUsage, basicConstraints and the reader
  authentication extended key usage are processed. Non-critical extensions are unaffected.
- Reader authentication and issuer trust under `TrustedCertificates` enforce `nameConstraints` on a reader CA, an
  intermediate or the configured root the same way (RFC 5280 §6.1.3), so a Sub-CA limited to one organisation, as
  GOV.UK Wallet issues to verifiers, is honoured rather than refused as an unprocessed critical extension. A critical
  `subjectAltName`, which RFC 5280 requires on a certificate with an empty subject, is processed the same way and so
  accepted on every trust path.
- `VerifierTrustPolicy.TrustedCertificates` refuses a link or QR Request Object with
  `OID4VPError.InvalidAuthorizationRequest` ("x5c certificate chain is not trusted") when its `x5c` leaf or an
  intermediate carries such an extension, and now honours the leaf's extended key usage when it has one: it must
  allow mdoc reader authentication (`1.0.18013.5.1.6` or `1.0.23220.4.1.6`) or any purpose (`2.5.29.37.0`), as
  ISO 18013-7 and HAIP's ISO profile verifiers do. A leaf issued for other purposes only, such as TLS, is refused.
  A leaf without an extended key usage, and `SystemAndCertificates` (the default), are unchanged.
- Issuer trust under `IssuerTrustPolicy.TrustedCertificates` now rejects a Document Signer, or an intermediate CA,
  that carries a critical X.509 extension the wallet does not process (RFC 5280 §4.2 and §6.1, ISO 18013-5 §9.3.3).
  keyUsage and basicConstraints are processed (pathLenConstraint not yet enforced), and so is the Document
  Signer's extended key usage when `documentSignerKeyUsage` names one. Received, stored and newly issued mdocs are all
  affected, through the existing issuer-untrusted results. Non-critical extensions are unaffected.
- With `documentSignerKeyUsage = null`, a Document Signer whose extended key usage is marked critical is now
  rejected, since the wallet was told there is nothing to check it against. Pass the OID the certificate shows
  instead. The default mDL purpose and named OIDs behave as before.
- A certificate sent at the end of the chain, above the Document Signer, is the trust anchor when it is one of the
  configured roots, self-signed or not; otherwise it is checked as a path element. A CA-signed Document Signer
  configured directly as a root is still not trusted on its own.

### Changed: the certificate an MSO names to sign its status list must fit the signer profile

- Under `TrustedCertificates`, the `certificate` in an MSO's `status_list` must now carry keyUsage digitalSignature,
  have no critical extension the wallet does not process, and sit inside its IACA's nameConstraints. If it has an
  extendedKeyUsage, that must include `id-kp-oauthStatusSigning` (1.3.6.1.5.5.7.3.45) or the configured
  `documentSignerKeyUsage`; other purposes alongside are allowed. A certificate that fails is reported as `invalid`
  with `step` `signer`, where it was accepted before (Token Status List §10, §11.3; RFC 5280 §4.2).
- When the MSO names no certificate, the Document Signer certificate signs the list as before.

## 0.6.1

### Added: `Logger.entries` keeps the SDK's last log lines for the host app

- `Logger` is now public. While `isLoggingEnabled` is true it keeps the most recent lines the SDK logs, at every
  level, and multipaz lines at INFO and above; with it false nothing is kept, and creating a wallet with it false
  drops what an earlier wallet kept. multipaz DEBUG lines are never kept,
  because they carry hex dumps of session and credential data. A host reads `Logger.entries` (oldest first) when
  something fails, for instance to show them on a failure screen, and `Logger.clear()` drops them.
- `Logger.configure(capacity, minLevel)` sets how many entries are kept (default 100) and the lowest level kept
  (default `DEBUG`; `NONE` keeps nothing), and clears the ring. Call it before `WalletFactory.getInstance`.
- Each `LogEntry` carries `level`, `tag` (empty for SDK lines, multipaz's tag otherwise), `message` and, for
  multipaz lines, the `throwable`. The SDK adds no timestamp.
- multipaz console output with `isLoggingEnabled` true now goes through the SDK's own printer: every level is still
  printed, but on Android as plain `System.out` lines rather than tagged `Log` calls. A `logPrinter` the host set on
  multipaz before creating the wallet still receives whatever is printed.
- Swift: the object is named `IdentityLogger` there, so it never clashes with Apple's `os.Logger`:
  `IdentityLogger.shared.entries`, `IdentityLogger.shared.clear()` and
  `try IdentityLogger.shared.configure(capacity:minLevel:)` (it throws on a non-positive capacity). No
  `WalletFactory` call changes.
- `LogLevel` gains `WARNING` (between `INFO` and `ERROR`) and its order is now meaningful. A Kotlin `when` over
  `LogLevel` without an `else` no longer compiles. Swift: additive (`LogLevel.warning`).

### Added: `resolveStatus(maxAgeSeconds)` for readers that need a fresher status

- `ReceivedMDocCredential.resolveStatus(maxAgeSeconds)` (Swift: `try await document.resolveStatus(maxAgeSeconds: 300)`)
  fetches the status list again when the cached copy was fetched that many seconds ago or more, so a revocation the
  issuer published since the last scan is seen; `0` fetches every time. The list's `ttl` and `exp` still apply, and
  the fresh list is cached for calls that set no limit. A negative limit throws `IllegalArgumentException`.
- `resolveStatus()` without an argument, `getVerificationSummary()` and `wallet.resolveStatus(credential)` are
  unchanged: a list is reused for its full `ttl`, which can hide a revocation for hours.
- The trade-off: each required refresh costs a network round trip; `0` requires one every time.
  A usable cached list can answer offline. If a refresh is required while offline, the call throws
  `RetrievalFailed` instead of falling back to the stale list.

### Added: a typed reason for every proximity retrieval failure

- `ProximityRetrievalEvent.Error.reason` now says why a retrieval ended, so readers no longer need to match the
  message text. The messages are unchanged. New `ProximityErrorReason` values:
  - `HolderTerminated`: the holder ended the session without responding, which is how a holder declines (or
    refuses the reader's certificate; the two can't be told apart).
  - `NothingDisclosed`: the response contained no documents.
  - `PresenterError`: the holder returned an error status, or a response with no data.
  - `VerificationFailed`: a signature, issuer trust, device key authorisation or digest check failed.
  - `ConnectionLost`: the connection failed after it was established.
- `Timeout` and `BleConnectionFailed` are unchanged, and `Unknown` covers everything else, such as failures before a
  connection exists. The reader's own `ProximityRetrievalSession.close()` is never reported as `ConnectionLost`.
- Closing a `ProximityRetrievalSession` now ends `events` with a final `Error` (`Unknown`, "Retrieval was closed by the
  reader", no `cause`) at every step, including a close before collection starts. Before, a close while connecting
  ended with no final event; a close while sending could hang until the engagement timeout or report a transport
  error. A close during engagement now also stops the NFC scan or QR fetch, and closes any transport already created.
- Cancelling the collector still just cancels, and now also sends the holder the session termination message.
  To close without a final `Error`, stop collecting before calling `close()`. In Swift, keep the `FlowWrapper` from
  `events` and call its `cancel()`: cancelling a Swift `Task` doesn't stop the collection.
- `ConnectionLost` covers any failure while sending the request or waiting for the response, not only
  `MdocTransportException`.
- `ProximityRetrievalException` has a `reason` property, `Unknown` unless set.
- Kotlin: a `when` over `ProximityErrorReason` without an `else` no longer compiles; add the new values or an `else`.
  Swift: additive, since Kotlin enums are exported as classes.
- The example wallets now decline a proximity request by closing the session, as `RespondableProximityRequest`
  documents, instead of sending an empty response, which readers saw as `NothingDisclosed`.

### Breaking: `mso_mdoc` queries must carry `meta.doctype_value`

- An `mso_mdoc` DCQL query must carry `meta.doctype_value` as a non-blank string, the MSO docType
  (OpenID4VP B.2.3). A query without one used to offer every mdoc in the wallet. It is now refused as an
  invalid request on the link, QR and DC API OpenID4VP paths, which ends the 0.5.2 workaround of omitting
  `meta`; 0.6.0 already matches `doctype_value` against the MSO docType correctly.
- An ISO (Annex C) DC API request with a blank `docType` is refused as `INVALID_REQUEST` instead of
  reporting no match.

### Breaking: link and QR requests from `x509_san_dns` and `x509_hash` verifiers must be signed

- `Wallet.getPresentationRequest` used to accept an `x509_san_dns` or `x509_hash` verifier's Request Object without
  checking its signature or certificate, so anyone could present a request under another verifier's name. It now
  refuses the request with `OID4VPError.InvalidAuthorizationRequest`, before matching credentials, using a key or
  contacting the `response_uri`, unless (OpenID4VP 1.0 §5, §5.9.3):
  - the Request Object is a JWS with `typ` `oauth-authz-req+jwt` and `alg` ES256 or ES384;
  - its `x5c` chain leads to a root `TrustConfiguration.verifierTrust` trusts (by default the platform trust store);
  - its leaf carries the `client_id`'s DNS name, or hashes to the `client_id`'s hash, and signed the Request Object;
  - its `client_id` is the one in the link or QR code.
- Every Request Object, including a pre-registered verifier's, must now name the same `client_id` as the link or QR
  code, prefix included (OpenID4VP 1.0 §5.10.1); one naming another verifier or leaving `client_id` out is refused. A Request Object can no longer set `clientIdType`
  itself: it is always derived from `client_id`.
- Under `VerifierTrustPolicy.TrustedCertificates`, `nameConstraints` (RFC 5280 §4.2.1.10) carried by a CA in the chain
  or by the configured root are enforced: every certificate below it must keep its subject and subject alternative
  names inside the permitted `directoryName` and `dNSName` subtrees and outside the excluded ones. A constraint of any
  other name form, or with a `minimum` or `maximum`, refuses the chain. `SystemAndCertificates` leaves them to the
  platform validator, which enforces them. The chain validates under one configured root: the one sent at the end of
  `x5c`, else the first whose key issued it.
- Verifiers under a private CA work once its root is added to `verifierTrust`. Pre-registered verifiers need no
  signature, but the `client_id` rule above applies; binding their `response_uri` is still to come. Requests through
  the Digital Credentials API are checked as before.
- `DefaultOID4VPOrchestrator` takes the wallet's `TrustConfiguration`; the four-argument constructor is kept.
  `verifyX509CertificateForRP` and `verifyX509HashForRP`, which returned `true` without checking anything, are
  removed.
- Fixed: an inline JSON Request Object containing exactly two dots was mistaken for a JWT and refused.
- Whitespace around a Request Object, such as a trailing newline on the `request_uri` response, is ignored rather
  than breaking its signature.
- A signed `x509_san_dns` or `x509_hash` Request Object whose `exp` has passed or whose `nbf` is still ahead is
  refused, allowing 60 seconds of clock skew, as Digital Credentials API requests already are (RFC 7519 §4.1.4–4.1.5).
  Neither claim is required, but one that is present must be a number of seconds, not a string.

### Added: `TrustConfiguration.verifierTrust` for OpenID4VP verifiers

- `TrustConfiguration` takes a new `verifierTrust: VerifierTrustPolicy`, saying which roots an OpenID4VP verifier's
  `x5c` certificate chain may lead to. `SystemAndCertificates(certificates)`, the default, accepts the platform trust
  store plus any roots you add; `TrustedCertificates(certificates)` accepts only yours, for example a trust
  framework's registrar roots, needs at least one, and takes EC certificates only. OpenID4VP 1.0 §5.9.3 requires the
  chain to be validated, so there is no option to skip it.
- Link and QR requests enforce it (see below). The Android Digital Credentials API keeps the per-call
  `trustedVerifierCertificates` of `processDCApiRequest`.
- Swift: the existing `TrustConfiguration` initialisers are unchanged; a five-argument one adds `verifierTrust:`. Both
  policies take the certificates as `[Data]`.

### Proximity: holder BLE role honoured on NFC

- A holder tapped by a reader now takes the negotiated-handover carrier for its configured `bleRoles`
  (ISO/IEC 18013-5 §8.3.3.1.1), as QR engagement already did, instead of the first BLE carrier the reader
  proposed. A reader offering only the other mode, which §6.3.2.3 does not permit, still gets a session in that
  mode and the holder logs the switch. A peripheral server carrier the reader offers carries no UUID, since
  §8.3.3.1.1.2 has the holder supply it in the Handover Select, so the holder now generates one instead of failing
  to open the transport. No API change for holders.

### Breaking: `ProximityConfig.Reader.bleRoles` takes `ProximityBLERole`

- `ReaderBLERole` is removed. `Reader.bleRoles` now takes the same `ProximityBLERole` values as the holder: the
  mdoc BLE modes the reader supports (ISO/IEC 18013-5 §6.3.2.3 requires both). Replace `ReaderBLERole.Central`
  with `ProximityBLERole.PeripheralServer` (the reader connects as BLE central) and `ReaderBLERole.Peripheral`
  with `ProximityBLERole.CentralClient`. The default is unchanged: both, with `PeripheralServer` preferred.
- Swift: `[.peripheralserver]` and `[.centralclient]`. New `ProximityConfig.Reader(bleRoles:)` and
  `ProximityConfig.Holder(bleRoles:)` set the roles with the default timeouts, which are published as
  `ProximityConfig.companion.DEFAULT_ENGAGEMENT_TIMEOUT_SECONDS` and `DEFAULT_SESSION_INACTIVITY_TIMEOUT_SECONDS`
  (`ProximityConfig.DEFAULT_…` in Kotlin).

### Fixed: overlapping proximity responses could reuse a session encryption counter

- Calling `RespondableProximityRequest.respond()` while another response in the same session was still being
  encrypted or sent could encrypt two messages under one AES-GCM counter, which ISO/IEC 18013-5 §9.1.1.5
  forbids, and deliver them out of order. Responses are now encrypted and sent one at a time per session, in
  order. Each request responds at most once: a second call returns `ProximityResponseOutcome.Failure` without
  sending. A response cancelled mid-send ends the session instead of leaving it open with an uncertain counter.
  
### Fixed: reader session transcript re-encoded the holder's engagement

- The reader rebuilt `DeviceEngagementBytes` from the parsed engagement instead of using the bytes it received,
  so a holder that orders its CBOR map keys differently or includes a field multipaz does not model derived
  different session keys and the first message failed to decrypt. ISO/IEC 18013-5 §8.1 requires the bytes as
  received. All three reader paths (QR, iOS NFC, Android NFC) now keep them. No API change.

### `AppIdNotSupportedException` asks integrators to contact iProov

- Its message now ends "Please contact iProov." instead of asking for the App ID to be sent to the support team.

### Active Authentication contract documented

- `DocumentChallengeResponder.withMrtd` and the README now state what to pass as `signature`: the chip's INTERNAL AUTHENTICATE response data to the 8-byte `DocumentChallenge` challenge, sent unchanged, with the status word removed and no re-encoding. Include DG15, and DG14 for EC keys. Pass `null`/`nil` only without DG15 or when Active Authentication failed. A Chip Authentication result is not conveyed. The README previously suggested the challenge also served Chip Authentication.
- Both example apps now send the chip's response to the server's challenge on a real NFC read. Before, they always sent no signature, so documents with DG15 could be rejected. The identity-components Android NFC reader now tries Active Authentication only when EF.COM lists DG15.

## 0.6.0

### Fixed: proximity reader authentication used a COSE algorithm wallets do not accept

- The reader's `ReaderAuth` COSE_Sign1 protected header now carries ES256 (-7) or ES384 (-35),
  the identifiers ISO/IEC 18013-5 requires, instead of the fully-specified ESP256 (-9) /
  ESP384 (-48). Holders that validate the header, including GOV.UK Wallet, rejected every
  signed request as an unsupported algorithm. The signature bytes are unchanged; only the
  label was wrong. No API change.

### Breaking: iOS credential storage requires an App Group

- `DeviceBoundAppleStorageEngine` takes `appGroupIdentifier` as the first parameter of every
  constructor, and every constructor can throw. The engine-less constructors, the iOS
  `getDeviceBoundStorageEngine` functions and the `WalletFactory.getInstance` overloads without a
  storage engine are removed; `getInstance(baseUrl:appGroupIdentifier:…)` variants build the SDK
  engine for you. Custom `StorageEngine` implementations and Android are unchanged.
  See [docs/features/migration-guide-0.6.0.md](features/migration-guide-0.6.0.md).
- Until the app is entitled to the group the wallet stays in the sandbox, as in 0.5.x. Once the
  container resolves, the sandbox file is moved into it: copied, verified, recorded, then deleted.
  No pre-sharing copy is left behind.
- The wallet file and its location markers are excluded from iCloud and device backups. Earlier
  releases passed an unrecognised resource key, so the exclusion never took effect. It is now
  applied on every save and every open, and to the moved file before the sandbox copy is deleted.
  Restoring a backup onto another device therefore yields an empty wallet, rather than a file its
  device-bound key cannot decrypt.
- The SDK records which App Group holds the wallet. A lost entitlement, a different group while the
  old one still holds data, or a container owned by another app throws `StorageLocationException` (a
  `StorageException`) instead of opening an empty wallet. `deleteAll()` clears every location the
  app owns and never touches another app's container. Use an App Group dedicated to the app and its
  extension.
- `keychainAccessGroup` stays optional and is the Digital Credentials API switch. Without it
  `isDCApiAvailable()` is false, `digitalCredentialsStatus()` returns `NOT_CONFIGURED` and
  registration is a no-op. Requesting sharing without the App Group entitlement fails at
  construction.
- Rolling back to 0.5.x after the move is not supported; that version reads the sandbox only.
- Engine instances in one process share a lock and reload when the file on disk has changed under
  their cache, so a second engine on the same wallet can no longer overwrite newer data. Construct
  one engine per process; the extension never writes the shared wallet.

### Breaking: issuer and reader trust move to `TrustConfiguration`

- Trust is now set once for the wallet in `TrustConfiguration`, passed to `WalletFactory.getInstance`, instead of
  per session in `ProximityConfig` or per request in `DCApiConfig`. It applies to issuance, status checks,
  proximity and the iOS Digital Credentials API. Existing `getInstance` signatures are unchanged; new overloads
  take a `trustConfiguration`.

  | Removed | Use instead |
  |---|---|
  | `ProximityConfig(issuerTrust = …)` | `WalletFactory.getInstance(…, trustConfiguration = TrustConfiguration(issuerTrust = …))` |
  | `ProximityConfig(readerTrust = …, trustedReaderCertificates = roots)` | `TrustConfiguration(readerTrust = ReaderTrustPolicy.EnforceIfPresent(roots))` |
  | `DCApiConfig(…)` passed to `digitalCredentialsRequest` | the same `TrustConfiguration.readerTrust` |
  | `ProximityConfig()` | `ProximityConfig.Holder()` to present, `ProximityConfig.Reader()` to retrieve |

- On iOS the Identity Document Provider extension builds its own wallet, so pass it the same `TrustConfiguration`
  as the app. The Android Digital Credentials API is not covered: `processDCApiRequest` keeps its per-call
  `trustedVerifierCertificates`.
- Details are under *Credential verification status* and *Proximity: holder and reader configuration* below. See
  [Upgrading to 0.6.0](features/migration-guide-0.6.0.md#breaking-changes).

### Credential verification status

- New `TrustConfiguration`, passed to `WalletFactory.getInstance`, says which issuers the wallet
  trusts: `issuerTrust` holds the IACA root certificates (ISO/IEC 18013-5 §9.3) and applies at
  issuance, to status checks and to the proximity reader. Under `TrustedCertificates`, an issued
  mdoc whose Document Signer chain doesn't reach a root is refused (`untrusted_issuer` in the
  issuance summary's errors). The default stays `TrustAll`, for development only.
- `TrustConfiguration.issuerTrustByType` gives a credential type (an mdoc `docType`) its own
  `IssuerTrustPolicy` in place of `issuerTrust`, so mDLs and, for example, photo IDs from another
  issuer can each chain to their own roots. `IssuerTrustPolicy.TrustedCertificates` gains
  `documentSignerKeyUsage`: the extended key usage the Document Signer must carry. It defaults to
  mdlDS (`1.0.18013.5.1.2`), so existing configurations behave as before; pass another OID, or null
  for issuers whose Document Signers carry none. `TrustConfiguration` throws at construction for a
  root that isn't DER X.509, a malformed OID, or a `docType` key with surrounding spaces. In Swift,
  `TrustedCertificates` and `ProximityConfig` also accept certificates as `[Data]`, so integrators
  no longer build `KotlinByteArray`s.
  See [Trusting credential issuers](../README.MD#trusting-credential-issuers).
- Breaking: `ProximityConfig.issuerTrust` is removed; set it once in `TrustConfiguration`. New
  `getInstance` overloads take a `trustConfiguration`, existing `getInstance` signatures are
  unchanged, and the Swift overlay's variants take one with a default. Under `TrustAll`, wallet
  creation logs at info level which docTypes aren't checked, and an mdoc summary never concludes
  `VALID`.
- New `wallet.resolveStatus(credential)` and `resolveStatusById(credentialId)` return an mDL's
  `CredentialStatus` from its IETF Token Status List (draft-ietf-oauth-status-list-21): `Valid`,
  `Invalid`, `Suspended`, `ApplicationSpecific` or `Reserved`, matching the EUDI wallet libraries.
  When no status can be established they throw a `CredentialStatusException` (`NoStatusReference`,
  `InvalidCredential`, `Unsupported`, `RetrievalFailed`, `VerificationFailed` or `IndexOutOfBounds`)
  whose `details["cause"]` says why.
- The example readers show each received mDL's status. Once the session completes, each document
  card runs `getVerificationSummary()` on the `ReceivedMDocCredential` and shows the same badge and
  per-check rows as a held credential, with a button to check again. The sheet's heading is the
  session result rather than "Verified": a document's status isn't known until its card has
  checked it, and one that can't be established shows as an issue, never as valid.
- Breaking: `Credential.getVerificationSummary()` is a suspend function (Swift `try await`). For an
  mDL it reports the issuer signature and digests (`issuer_signature`), issuer trust (
  `issuer_trust`), MSO validity (`expiry`, `valid_from`) and the `status_list` result.
- As Token Status List §8.3 requires, an mDL is validated before its status is checked (its
  signature, digests, signing date, issuer chain and validity, with 60 seconds of clock skew), and
  its status list isn't fetched if that fails. At issuance, an mdoc whose `docType` doesn't match
  the requested configuration is refused. The list must be signed by the certificate the MSO names
  for it, or else by the mDL's Document Signer. Hosts in `TrustConfiguration.jwksStatusListHosts`
  are instead verified with the key their `/.well-known/jwks.json` publishes, an opt-in ecosystem
  convention. Lists with a `ttl` are cached in memory for that long.
  See [docs/features/credential-status.md](features/credential-status.md).
- An expired SD-JWT VC is now reported as `EXPIRED`. The expiry result was previously discarded.

### Proximity: holder and reader configuration

- Breaking: `ProximityConfig` is now sealed, with `ProximityConfig.Holder` for
  `startProximityPresentation` and `ProximityConfig.Reader` for every `startProximityRetrieval`
  overload, so a session's role is fixed by its type. Both keep `engagementTimeout` and
  `sessionInactivityTimeout`. `Holder.bleRoles` is the BLE mode the holder advertises, as before.
  `Reader.bleRoles` is new: the BLE roles the reader may take (`ReaderBLERole.Central`,
  `ReaderBLERole.Peripheral`), defaulting to both with Central preferred, and the session fails with
  a clear message when the holder offers neither. Kotlin callers can omit the config; Swift passes
  `ProximityConfig.Holder()` or `ProximityConfig.Reader()`, or sets the roles and timeouts through
  `init(bleRoles:engagementTimeoutSeconds:sessionInactivityTimeoutSeconds:)`. The `Duration`
  properties reach Swift as their raw `Int64` encoding, not seconds; read `engagementTimeoutSeconds`
  and `sessionInactivityTimeoutSeconds` instead.
- Breaking: reader trust moves to the wallet. `TrustConfiguration.readerTrust` takes a sealed
  `ReaderTrustPolicy` (`DoNotEnforce(certificates)`, `EnforceIfPresent(certificates)`,
  `AlwaysRequire(certificates)`), validated as DER at construction and applied to proximity on both
  platforms and to the iOS Digital Credentials API (ISO/IEC 18013-7 Annex C). `DoNotEnforce` accepts
  every reader and, given roots, still reports in `readerAuth` which readers chain to them;
  `AlwaysRequire` needs at least one root, or the wallet refuses to build. The iOS extension builds
  its own wallet, so it needs the same `TrustConfiguration` as the app. The Android Digital
  Credentials API is not covered: signed OpenID4VP requests keep the per-call
  `trustedVerifierCertificates` of `processDCApiRequest`, and `org.iso.mdoc` requests carry no
  reader authentication check. `ProximityConfig.readerTrust` and `trustedReaderCertificates`,
  `DCApiConfig`, and the `config` parameter of the iOS `digitalCredentialsRequest` are removed. In
  Swift, all three policies accept the certificates as `[Data]`. See [Upgrading to
  0.6.0](features/migration-guide-0.6.0.md#breaking-changes).
- `RespondableProximityRequest.raw` carries the `DeviceRequest` as received, after session
  decryption, as base64url CBOR, and `sessionTranscript` the SessionTranscript it was signed over,
  so integrators can inspect the request or verify reader authentication themselves. `request.raw`
  on the Digital Credentials API is the request JSON, whose transcript follows from it and the
  origin.
- On QR engagement, the reader reduces a BLE carrier that advertises both modes to the one it takes,
  where it previously failed the session with "Only Central Client or Peripheral Server mode is
  supported at one time". NFC engagement already received single-mode carriers from multipaz.
- On iOS NFC engagement, a holder whose carriers include no BLE mode the reader may take now fails
  the session with that message, where the scanning sheet previously kept polling. A holder offering
  only a non-BLE carrier is refused on every engagement path alike, since only BLE carries the
  transfer.

### Credential presentation

- DCQL `meta.doctype_value` now matches an mdoc's MSO `docType`. Claim paths continue to select the
  namespace and element independently. Verifiers that incorrectly supplied a namespace as the
  doctype must correct their queries.
- Malformed mdoc claim paths, empty `claims` arrays, and `claim_sets` without `claims` are rejected.
  Redirect presentation requests report these through `OID4VPError.InvalidAuthorizationRequest`.
- DC API matching reports `NoMatch` when required credential queries or sets cannot be satisfied,
  including when only optional credentials match.
- Submission validation checks the selected credential, including a reloaded copy, rather than the
  first candidate. The Android picker reuses the matched credential and its matching claims.
- Submissions must include all requested claims when `claim_sets` is absent, or cover a complete
  permitted option when it is present. A narrower or alternative option is accepted when the
  selected credential satisfies every disclosed claim, including value constraints. Incomplete
  selections are rejected before signing: DC API returns `INVALID_REQUEST`, and redirect
  presentation returns `PresentationOutcome.Declined`. Requests with no selectively disclosable
  claims still allow empty selections.
- ISO mdoc DC API requests include elements whose `intent_to_retain` is false. Empty or absent
  element requests retain doctype-only matching and disclose no selectively disclosable elements.
- `trusted_authorities` uses the OpenID4VP `{type, values}` wire format. AKI queries match
  certificate Authority Key Identifier bytes in either mdoc or SD-JWT certificate chains; unknown
  types and missing identifiers do not match. This filters candidates and does not replace the
  verifier's issuer-trust checks. Programmatic callers should use
  `CredentialQuery.trustedAuthorityQueries`; the old issuer-name `trustedAuthorities` property is
  deprecated and no longer serialized.
- Empty ISO `docRequests` lists are rejected at session creation. Responses with no disclosed issuer
  items omit the optional `issuerSigned.nameSpaces` field.
- `RespondablePresentationRequest.decline()` sends the verifier an `access_denied` error with the
  request's `state` (`direct_post` and `direct_post.jwt`). For `direct_post.jwt` the error is
  encrypted to the verifier's key when one is usable. Explicit content-encryption lists are
  respected; an incompatible list uses the plain error fallback. It returns the verifier's
  `redirectUri` and throws if the verifier can't be told within 30 seconds; a `dc_api` request
  throws `OID4VPError.UnsupportedResponseMode`. A new initializer takes `onDecline`; the existing
  one is kept.
- Both example apps' sharing modals now use **Decline**, wait for the notification, and follow the
  verifier's returned redirect without reporting credentials shared. Duplicate responses and
  implicit dismissal are blocked while responding. Failures allow the user to close locally without
  claiming verifier receipt. Compose's `PresentationRequestSheetProvider` has a new `onDeclined`
  callback for the result; the existing three-argument overload is kept.
- Sharing now gives the verifier 30 seconds to answer once the response is sent; user authentication
  beforehand doesn't count. `respond()` throws `ApiException.TimeoutError` when that deadline or the
  HTTP client's own timeout expires, instead of returning `PresentationOutcome.Declined`. On timeout
  both apps allow local **Close** and prevent another response on that request, since verifier
  receipt is uncertain.
- `RespondablePresentationRequest.respond()`/`decline()`, `Query.execute()` and the public
  `DefaultOID4VPOrchestrator` functions are annotated `@Throws(Throwable::class)`, so any Kotlin
  error reaches Swift as an `NSError` instead of terminating the app. Java callers of the
  non-suspend functions now see `throws Throwable`.
- Both examples' QR/deep-link flows reject DC API response modes with an unsupported-request
  message. DC API requests continue through the browser/OS credential-provider flow.
- `direct_post` and `direct_post.jwt` requests that also carry `redirect_uri` are rejected with
  `OID4VPError.InvalidAuthorizationRequest`, as OID4VP §8.2 requires.
  `PresentationOutcome.Success.redirectUri` now comes only from the verifier's response; the SDK no
  longer falls back to the request's `redirect_uri`.

### DC API security and errors

- ISO mdoc session transcripts and verifier identity use the platform-supplied calling origin. A
  conflicting origin in the request is rejected. Calling origin and nonce must be non-blank.
- Encrypted mdoc DC API responses bind the signed session transcript to the actual response
  encryption key's JWK thumbprint, including when browser handover information is supplied.
- ISO mdoc reader authentication covers the DeviceRequest 1.1 request-level `readerAuthAll` as well
  as per-document `readerAuth`. Each signature's chain must reach the roots in
  `TrustConfiguration.readerTrust` with the reader-authentication EKU, and every signature present
  must be trusted. Under the default `EnforceIfPresent`, a request signed only by an untrusted
  `readerAuthAll` is now rejected rather than treated as unsigned. Applies to the iOS Digital
  Credentials API and proximity alike.
- Signed OpenID4VP DC API requests require the platform origin to appear in `expected_origins`;
  missing, empty, or mismatched values return `INVALID_REQUEST` before credential access. Unsigned
  requests ignore this parameter.
- Signed OpenID4VP DC API requests (`openid4vp-v1-signed`) are verified: `typ` must be
  `oauth-authz-req+jwt`, `alg` must be ES256 or ES384, the `x5c` chain must reach the platform trust
  store or an anchor passed as `trustedVerifierCertificates` to `Wallet.processDCApiRequest`,
  `client_id` must bind to the leaf certificate (`x509_san_dns` or `x509_hash`), the leaf's KeyUsage
  must include `digitalSignature` when the extension is present, the signature must verify, and
  unsupported JOSE critical headers are rejected. When the Request Object carries `exp` or `nbf`,
  they must be numeric dates and are enforced with a 60-second clock-skew allowance (RFC 7519). Any
  failure returns `INVALID_REQUEST`.
- `response_type` and `response_mode` are required on incoming requests; `response_mode` must be
  `dc_api` or `dc_api.jwt`; `response_type` other than `vp_token` returns
  `unsupported_response_type`; requests carrying `transaction_data` are rejected with
  `invalid_transaction_data`; `client_id` is ignored on unsigned requests. Other parameters not
  defined for the DC API (OpenID4VP Appendix A.2) are dropped before decoding, so a value of an
  unexpected type, such as an object `state`, no longer rejects an otherwise valid request.
- Android returns OpenID4VP protocol errors inside the fulfilled DC API response (
  `{ "error": ... }`, Appendix A.4) instead of a platform exception; internal and signing failures
  map to `server_error`, no matching credential to `access_denied`, and user cancellation to the
  platform cancellation exception.
- Encrypted (`dc_api.jwt`) responses echo the recipient key's `kid`, require an explicit supported
  JWK `alg`, default `enc` to A128GCM only when the supported-algorithms parameter is absent, reject
  an explicit list with no mutual algorithm, and carry only `vp_token` in the JWE payload.
- A caller's disclosure selection can narrow the reader's request but never widen it; elements the
  reader did not request are dropped and logged by identifier. Applies to proximity and the DC API
  alike.
- Storage and signing failures return fixed messages instead of wallet-internal exception text.
  Registration failures are contained at the wallet's DC API request boundary.
- User cancellation of key authentication maps to `user_cancelled` during matching and
  `UserDeclined` during response building. Android returns a credential cancellation exception.
  Coroutine cancellation continues to propagate.
- For compatibility, `DCApiMatchResult.InvalidRequest` remains the existing failure container.
  Inspect its `code` to distinguish invalid input, internal failure, and user cancellation.

`meta.doctype_value` is still optional in the SDK for compatibility with the temporary workaround
for 0.5.2. OpenID4VP requires it in verifier queries. A release containing the matching fix should
be adopted before that leniency is removed.

### Digital Credentials API: iOS and registration

- iOS 26 support for ISO/IEC 18013-7 Annex C presentation through an Identity Document Provider
  extension: credentials are registered with `IdentityDocumentServices` (expiry taken from the MSO
  `validUntil`), the extension parses and answers requests with
  `RespondableDigitalCredentialsRequest`, and wallet-level `TrustConfiguration.readerTrust` controls
  reader trust. The session validates the envelope, EncryptionInfo and reader key on the P-256 curve,
  and applies the configured reader-authentication policy before claim-selection UI and signing.
  Apple's initial user authorization must happen first because the platform only releases the raw
  request inside `sendResponse`.
- The app and extension share storage through an App Group container and a keychain access group (
  `DeviceBoundAppleStorageEngine`). A missing shared access group is rejected when SDK-owned keys
  exist; unregistering all documents does not need key sharing. Existing keys are moved and the
  credential file is moved into the shared location on first launch (the sandbox copy is deleted
  after verification), an unreadable pre-sharing file surfaces as an error instead of an empty
  wallet, deletion removes every owned copy, and DC API registration refuses to advertise documents
  whose keys the extension could not reach.
  See [iOS keychain sharing](features/ios-keychain-sharing.md) and the README section "Digital
  Credentials API (iOS)".
- `delete()` and `destroy()` clear the wallet's DC API registrations before wiping it. Without the
  document-provider entitlement, or before the user allows the app, iOS refuses the registration
  store and there is nothing to clear, so both complete instead of throwing after the wipe.
- The Swift bridge deploys to iOS 16.0 with HPKE (iOS 17+) guarded, so the framework loads on iOS
  16; serialized origins bracket IPv6 hosts.
- Android registry failures and cancellation propagate to callers; tracking updates only after
  successful writes. Context-only registrars can remove credentials after their first successful
  synchronization. Android `unregisterCredential` rewrites the Credential Manager registry without
  the removed credential; both registries are always written, so an emptied wallet stops matching.
- `isDCApiAvailable()` and `isCredentialRegisteredForDCApi(...)` keep their synchronous signatures.
  On iOS the former requires OS support (26+) and configured storage/key sharing; authorization is
  reported separately by `digitalCredentialsStatus()`. The latter reflects registrations made
  through this wallet instance.
- Kept for 0.5.2 callers and deprecated in 0.6.0:
  `Wallet.registerCredentialForDCApi(metadata)` (iOS registers that one credential, Android logs and
  returns, as in 0.5.2), `DCApiOrchestrator.registerCredential(metadata)`,
  `DCApiRegistrar.registerCredential(metadata)`, `OpenID4VPResponse`, and
  `DeviceResponse.buildForDCApi` / `buildForProximity` (renamed `buildForOpenID4VPDCApi` /
  `buildWithSessionTranscript`). `DCApiResponse.forOpenID4VP` / `forOpenID4VPJWT` accept their 0.5.2
  arguments; `state` is ignored because it is not defined over the DC API.
- **Removed:** `createPlatformDCApiRegistrar()`, which was public by omission in 0.5.2. It is
  internal plumbing; use the `Wallet` registration methods.

HAIP 1.0 §5.2 multi-signed OpenID4VP requests remain unsupported; these changes do not establish
full HAIP conformance.

### Swift error propagation

- Added missing `@Throws` declarations to exported presentation, matching, parsing, storage,
  networking, factory, and validating-constructor APIs, including Apple `actual` implementations.
  Ordinary Kotlin failures on these paths can now reach Swift as errors.
- **Swift source change:** newly throwing synchronous calls, including `WalletFactory.getInstance`,
  require `try` and error handling. The Swift key overlay and example callers are updated.
- Apple OID4VCI and DeviceCheck completion callbacks now deliver conversion failures through the
  suspended operation, and skip late callbacks after cancellation/completion.
- See [Apple error handling](apple-error-handling.md) for the declaration conventions, verification
  commands, and limits for properties, callbacks, and generated data-class copies.

### Proximity: BLE link loss no longer crashes the app

- multipaz is updated from 0.99.0 to 0.100.0. When the other device dropped BLE mid-session (the app
  was killed or Bluetooth was turned off), the BLE central (the reader by default, or a holder
  configured with `ProximityBLERole.CentralClient`) crashed on Android with an uncatchable
  `java.lang.Error: Peripheral unexpectedly disconnected` thrown from a Bluetooth callback. The
  session now ends with `ProximityRetrievalEvent.Error` or `ProximityPresentationEvent.Failure`, and
  the transport is closed. While waiting for a message, the error reads
  `Failed while waiting for message`. A holder acting as the GATT peripheral (the default) still
  doesn't see the drop. It ends with `Session timed out` after `sessionInactivityTimeout`, as
  before.
- A malformed BLE data chunk from the other device also crashed the app on Android and iOS. It now
  fails the session the same way.
- A failed `DeviceResponse` signature or digest check no longer reports
  `Error verifying document N in DeviceResponse`. `ProximityRetrievalEvent.Error.message` now
  carries the underlying failure.
- On Android, a failing BLE L2CAP connection is now retried for up to about a minute, so the session
  ends with `Session timed out` when `ProximityConfig.engagementTimeout` expires, rather than
  failing straight away.

### Documents: reading the chip through the iProov NFC service

- New `addDocumentWithMrz(…, nfcServiceRead)` and `addDocumentWithFields(…, nfcServiceRead)`
  overloads opt in to having the iProov NFC service read the chip, through the iProov NFC reader
  SDK. The app then uploads no data groups, SOD or AA signature: the platform fetches the read
  itself. The platform team enables the mode per app.
- When the mode is on, the returned `DocumentChallenge` carries `nfcServiceReadToken`: pass it
  unchanged to the reader SDK, then pass the read's completion code to
  `DocumentChallengeResponder.withNfcServiceRead(completionCode)`. A null token means read the chip
  on the device, as before.
- If `init/doc` answers 456 (mode not set up for this app) or 422 (a server from before the mode),
  the SDK falls back to an on-device read with a fresh secret, so opting in never breaks adding a
  document. The platform's other errors arrive as `ApiException.HttpError`; see
  [Reading the chip through the iProov NFC service](../README.MD#reading-the-chip-through-the-iproov-nfc-service)
  for what each status means.
- Additive: existing signatures and Objective-C selectors are unchanged.

### Logging

- With `isLoggingEnabled` on, debug logs no longer contain End-User data. That covers the `vp_token`
  and DeviceResponse, presentation submissions, credential offers (which include pre-authorized
  codes), identity-platform request and response bodies (which include MRTD data groups), request
  headers, and the iOS issuance access token and issued credentials. They now log the request path,
  the HTTP status and the offer versions instead. Session-transcript and handover hex, which carry
  no holder data, are still logged for interoperability debugging.
- With `isLoggingEnabled` off, the SDK no longer prints stack traces or JWK thumbprint details, and
  the iOS JWE helper no longer writes to the unified log. A credential that fails to load is now
  logged by exception type only, without the stored record.

### multipaz output follows the logging flag

- With `isLoggingEnabled` off, multipaz's own debug and info output, for example from every
  proximity BLE session, no longer reaches Logcat or the console. It printed in every build because
  multipaz enables debug logging by default. Its warnings and errors are still printed. With logging
  on, multipaz logs as before.

### iOS issuance signing errors keep their message

- When proof or key-attestation signing failed during iOS issuance, for example when the user
  cancelled Face ID, the reason was lost. The error showed a generic "The operation couldn't be
  completed". The bridge stored the message under the literal key `"NSLocalizedDescriptionKey"`, but
  the constant's value is `"NSLocalizedDescription"`. It now uses the constant, so the reason
  reaches `OID4VCIException`.

### Logging

- The SDK's HTTP client now logs only when `isLoggingEnabled` is true. When it does, it logs each request's method, URL and response status, but no headers or bodies. The one exception: a response that fails to parse is logged with its parse error, which can quote part of the body. Previously it logged every request's URL and request and response headers whatever the flag said: to Logcat on Android, to stdout on iOS. Those headers included `x-instance-id` and, on iOS, `x-ios-assertion`.

### Android: minified release builds

- Host apps with `minifyEnabled true` failed in R8 with five missing `io.ktor` classes. The iProov KMP dependency brought in Ktor 2's OkHttp engine, which can't work against the Ktor 3 the SDK uses. The SDK now excludes that engine, and its own HTTP client uses the Ktor Android engine explicitly. No consumer ProGuard rules are needed: the libraries that need rules ship their own.

### No third-party request at registration

- The SDK no longer fetches claim display names from `https://cache.svipe.net/translations-en.json`. Previously it fetched them at registration, and on legacy login requests until a fetch succeeded. Each fetch sent the wallet's `x-instance-id`, session id and user agent to that host. If the host was unreachable, `register()` failed after the wallet was already registered. The same 65 English names are now built into the SDK, so `Claim.displayName` and `IdentityPlatformInterface.getTranslations()` return the same values as before. Wallets whose registration failed on that fetch now get the labels too.

### identity-components: no debug output

- `identity-components` no longer prints progress or debug output: about 60 `println`, `Log.i` and `printStackTrace` calls, mostly in the Android NFC and MRZ readers. It has no logging flag, so they printed in every build. Warnings and errors on real failures stay, and carry no MRZ, data-group or claim values. The NFC read-error warning logs only the exception type, because jmrtd's message can quote a malformed date of birth.

### Android: wallet file excluded from backups

- The default Android storage engine now keeps its wallet file in `noBackupFilesDir`, which Android never includes in cloud backups or device-to-device transfers. The file is encrypted with a Keystore key that never leaves the device, so a restored or transferred copy could never be decrypted. An existing file in `filesDir` is moved there the first time it is used; if the move fails, the old file keeps being used. `deleteAll()` also removes any copy left in `filesDir`. A backup made by an earlier release, or a device-to-device transfer from a phone still on one, can still carry the old file. It is moved like any other, and it can't be decrypted on the new device.
- Wallet writes are now atomic. Each write goes to a temp file beside the wallet, is synced to disk, then renamed over the wallet, one write at a time within the app's process. A crash or kill mid-write, or two writes at once, can no longer leave a truncated, undecryptable wallet. Two concurrent writes can still lose one of their updates. `deleteAll()` also removes a temp file left by an interrupted write.
- Hosts no longer need backup rules for the default engine. The README's rules applied only to `EncryptedPreferencesAndroidStorageEngine`'s preferences file, and now say so.

### iOS privacy manifest

- `iProovIdentity.framework` now ships a `PrivacyInfo.xcprivacy` in each slice of the XCFramework, for both SwiftPM and CocoaPods.
- It declares the two required-reason APIs the framework uses: file timestamps (`C617.1`), used to detect wallet-file changes, and user defaults (`CA92.1`), used by the embedded iProov KMP layer.
- It also declares the data the SDK collects: a device ID and sensitive information, meaning the document's biometric face image (DG2) that is uploaded with the identity document. Both are linked to the user, used for app functionality, and not used for tracking.
- Face biometrics stay declared by `iProov.framework`'s own manifest.
- Apps without their own declarations for these were rejected on upload with ITMS-91053.

### iProov Biometrics SDK versions

- The README now states the iProov Biometrics (Face) SDK versions the Identity SDK is built and tested against: Android 11.1.x (11.1.1, resolved transitively) and iOS 13.x from 13.1.0. The Identity SDK doesn't embed the Face SDK. The Android install snippet pins `11.1.1` instead of `<latest-version>`. The podspec now requires `iProov ~> 13.1`, matching SwiftPM's `from: "13.1.0"`; before, it accepted any version. That includes iProov 14.0.0, published on 15 Oct 2026, which this SDK isn't built against. Until 0.6.0, CocoaPods users of 0.5.2 should add `pod 'iProov', '~> 13.1'` to their Podfile.

### iOS face flows keep the typed error

- On iOS, errors delivered to `FlowWrapper.collect`'s `onError` now carry the Kotlin exception, as the async APIs' errors already did. This covers `addFaceVerification`, `addDocumentWithReference`, `FaceReverificationRequest.verify` and the proximity session `events`. `(error as NSError).kotlinException as? ApiException.HttpError` gives the `statusCode`, `errorCode` and `recoveryMessage` of a failed identity-platform call. The error's domain, code and `localizedDescription` are unchanged.

### Android: no backup agent forced onto host apps

- The SDK's manifest no longer declares `android:backupAgent` (`BackedUpKeyValueStorage`) or the `com.google.android.backup.api_key` meta-data. Both were merged into every host app.
- The agent had no zero-argument constructor, so it crashed the app whenever Android bound it, for example during a device-to-device transfer on Android 12+ (Samsung Smart Switch included), which `allowBackup="false"` doesn't prevent on some manufacturers' devices for apps targeting API 31+.
- For hosts that allow backup without `fullBackupOnly`, the agent also switched them to key/value backup, silently turning off Auto Backup for their own data. Auto Backup and D2D now run for host apps again. Hosts using `EncryptedPreferencesAndroidStorageEngine` should add the README's backup rules. Hosts with 0.5.x users should exclude `file/com.iproov.identity` and keep the rule, because backups taken before 0.6.0 can still hold that file; see the migration guide.
- A host declaring its own backup agent no longer needs `tools:replace`.
- **Removed** (all unused): `BackedUpStorageEngine`, whose every call threw; `BackedUpKeyValueStorage`; and Android's `getSyncedKeyValueStorage()`. It is unchanged on iOS. See the [0.6.0 migration guide](features/migration-guide-0.6.0.md#android-and-kotlin-multiplatform).

### iOS device ID stays on the device

- On iOS, the keychain item holding the device ID (the source of `x-instance-id`) is now `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. It is never restored onto a different device, whether from that device's backup or through device migration. Previously a phone restored from another device's backup kept the old instance ID while its wallet, excluded from backups, started empty. A backup restored onto the same device still restores the ID, as Apple does for ThisDeviceOnly items.
- On the app's first launch with this release, the existing ID is moved to the new accessibility class with its value unchanged. The App Extension doesn't write it.
- The public `Keychain.set` now stores every item with that accessibility, updating an existing item in place rather than deleting and re-adding it.

### Identity-platform HTTP errors

- `ApiException.HttpError` has a new read-only `retryAfter` property. It holds the response's `Retry-After` header exactly as sent, which is either a number of seconds or an HTTP-date. Use it with `statusCode` (for example 429) and `errorCode` to decide when to retry.
- An error response whose body isn't a JSON object, such as a plain-text or empty 429 from a gateway, now surfaces as `HttpError` with its status. The first 200 characters of the body text become the `message`. Previously it surfaced as a JSON parsing exception with no status.
- The same applies to JSON fields that aren't plain values, such as an `error` object. Constructors and `copy` are unchanged.
- Two side effects follow from keeping the status:
  - A verifier's `request_uri` that answers with a non-JSON error now surfaces as `HttpError` rather than `OID4VPError.InvalidAuthorizationRequest`, as a JSON error already did.
  - A non-JSON 404 at registration now surfaces as `AppIdNotSupportedException`, as a JSON 404 already did. Check `baseUrl` before contacting support.

### Android 8–11: wallet storage works

- On Android 8–11 (API 26–30) the default storage engine couldn't read back anything it had written. Every operation after the first write failed with `Decryption failed: no such algorithm: ECDH for provider AndroidKeyStore`, so the wallet was unusable. Its ECIES scheme needs ECDH inside the AndroidKeyStore to decrypt, which only exists from API 31.
- Below API 31 the engine now uses an AES-256-GCM key held in the AndroidKeyStore. The access policy and `setUnlockedDeviceRequired` apply to it as before. Once that key exists it stays in use after an OS upgrade to Android 12 or later, so the data stays readable. Installs that start on API 31+ keep the existing key, so nothing changes for them. API 26 remains the minimum.
- Data written on API 26–30 by earlier releases could never be decrypted there. The SDK now discards it and logs once, so the wallet starts empty and the app registers again. No app code is needed. Any other read failure still throws, so an authentication failure can never wipe a readable wallet.
- `deleteAll()` also removes the unusable EC key an earlier release left behind, so a later write on Android 12+ can't reuse it. A device that moved to Android 12+ while still on an earlier release has that key too, and it can never decrypt there either: the SDK discards that data once in the same way and continues with the AES key.
- With an access policy that requires authentication, the AES key also needs it to encrypt, so writes now prompt when needed, as reads already did.

### Android: storage protected by user authentication

- With `UserPresent`, `AnyBiometrics` or `CurrentBiometrics`, storage built the documented way (`getDeviceBoundStorageEngine(policy)`, which holds the Application context) couldn't prompt. Once the validity window lapsed, every read threw `IllegalStateException`. The SDK now shows the prompt on whichever Activity is in the foreground, which it tracks itself. This also covers an engine built with an Activity that has since been recreated. For an engine holding the Application context with no Activity in the foreground, it throws `KeyPairAuthenticationError`. Storage calls that need authentication at the same time now share one prompt. Before, each showed its own, and the second cancelled the first, so that call failed with `KeyPairAuthenticationError` ("Fingerprint operation canceled").
- On API 30+, enrolling a new biometric under `CurrentBiometrics`, or removing the screen lock under any gated policy, permanently invalidates the storage key. Reads used to prompt for nothing and fail again. They now throw `KeyPermanentlyInvalidatedException` straight away; call `deleteAll()` and register again.
- A policy that requires authentication now needs an `authenticationValidityDuration` above 0 for storage. With 0, a prompt could never unlock the key, so storage now fails with an `IllegalArgumentException` that says so. After changing to a duration above 0, call `deleteAll()` once, because the existing key keeps the parameters it was created with.

### Face capture feedback codes

- `VerificationEvent.Error` has a new read-only `feedbackCodes` property: the iProov feedback codes behind a failed face capture, such as `ambiguous_outcome`. Branch on these rather than on the message, which is localized text. `message` is unchanged.
- When the iProov SDK reports an error with no message, `message` is now the error's title, for example the camera-permission or unsupported-device title. Previously it was a fixed "Verification failed.". Constructors and `copy` are unchanged.
- On iOS, a face capture started after an earlier one in the same app session no longer begins with that earlier capture's result. The iProov layer kept the last result between sessions, so the new capture could report the old failure, cancellation or success. Android already started clean.
- The event flows from `addFaceVerification`, `addDocumentWithReference` and `FaceReverificationRequest.verify` now complete after their final event. Before, they kept listening, so a later face capture in the same process also reached an earlier flow that was still being collected. On the new capture's success, that flow called the platform with its own, already-used token. Collectors that stop after a final event see no difference.
- Starting a face capture while another is still on screen, for example from a double tap, now cancels the earlier one and waits up to 5 seconds for it to end and its screen to close before launching. On iOS, relaunching straight away failed with `captureAlreadyActive`, or tried to present onto the closing screen, so no capture appeared.

### iOS: App Attest assertion after relaunch

- After an app relaunch, signed identity-platform requests now carry the `x-ios-assertion` App Attest header again. The SDK kept the App Attest key id only in memory and set it only during registration, so from the next launch on, every signed request went without an assertion. A registered wallet now restores the key id from storage before its first signed request. `initDocReference` and `refreshClaims` now also carry the assertion; they never did, even in the session that registered.
- If the stored key no longer works on the device, for example a custom storage engine restored onto a new phone, the signed request fails with an `AttestationException` instead of going out without an assertion. Call `delete()` and register again. `delete()` still wipes the wallet locally when the server revoke can't be signed. Calls made directly on `wallet.identityPlatformInterface` only carry the restored key after a `Wallet` method has run in the process.
