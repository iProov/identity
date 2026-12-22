import Foundation
import iProovIdentity

public extension MultipazX509CertChain {
    // Preserve the pre-0.102 Swift API with validity checks enabled for every certificate.
    func validate(validateAt: KotlinInstant, requireBasicConstraints: Bool) async throws {
        try await validate(
            validateAt: validateAt,
            requireBasicConstraints: requireBasicConstraints,
            validateValidity: true,
            validateCaValidity: true
        )
    }

    func validate(
        validateAt: KotlinInstant,
        requireBasicConstraints: Bool,
        completionHandler: @escaping @Sendable (Error?) -> Void
    ) {
        validate(
            validateAt: validateAt,
            requireBasicConstraints: requireBasicConstraints,
            validateValidity: true,
            validateCaValidity: true,
            completionHandler: completionHandler
        )
    }
}

// Kotlin exports certificate lists as [KotlinByteArray]; these take DER certificates as Data instead.
// They're disfavoured so an untyped empty literal, such as `certificates: []`, still picks the generated
// initialiser rather than becoming ambiguous.

public extension IssuerTrustPolicy.TrustedCertificates {
    /// Trusts a credential whose Document Signer certificate chains to one of `certificates`, the issuer's
    /// IACA root certificates in DER, and carries the mDL Document Signer key usage (1.0.18013.5.1.2).
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }

    /// Like `init(certificates:)`, but the Document Signer certificate must carry `documentSignerKeyUsage`
    /// instead, or no key usage when it is nil. Under nil a Document Signer that does carry a critical extended
    /// key usage is rejected, because the wallet has no purpose to check it against; pass its OID instead.
    @_disfavoredOverload
    convenience init(certificates: [Data], documentSignerKeyUsage: String?) {
        self.init(certificates: certificates.map(\.kotlinByteArray), documentSignerKeyUsage: documentSignerKeyUsage)
    }
}

public extension ReaderTrustPolicy.DoNotEnforce {
    /// Accepts every reader; with `certificates`, the reader CA roots in DER, `readerAuth` still reports which readers chain to them.
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }
}

public extension ReaderTrustPolicy.EnforceIfPresent {
    /// Accepts a signed reader whose chain reaches one of `certificates`, the reader CA roots in DER, and an unsigned one.
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }
}

public extension ReaderTrustPolicy.AlwaysRequire {
    /// Like `EnforceIfPresent`, but refuses an unsigned reader.
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }
}

public extension VerifierTrustPolicy.SystemAndCertificates {
    /// Accepts an OpenID4VP verifier whose chain reaches the platform trust store or one of `certificates`, root certificates in DER.
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }
}

public extension VerifierTrustPolicy.TrustedCertificates {
    /// Accepts an OpenID4VP verifier only when its chain reaches one of `certificates`, root certificates in DER,
    /// carries no critical extension the wallet does not process, and its leaf's extended key usage, if any, allows
    /// mdoc reader authentication (1.0.18013.5.1.6 or 1.0.23220.4.1.6) or any purpose.
    @_disfavoredOverload
    convenience init(certificates: [Data]) {
        self.init(certificates: certificates.map(\.kotlinByteArray))
    }
}
