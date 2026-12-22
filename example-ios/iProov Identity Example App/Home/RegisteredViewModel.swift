//
//  RegisteredViewModel.swift
//  iProov Identity Sample App
//
//  Created by Josh Everett on 04/07/2025.
//

import Foundation
import SwiftUI
import identity

@MainActor
class RegisteredViewModel: ObservableObject {
    @Published var legacyCredentials: [LegacyCredential] = []
    @Published var credentialSummary = CredentialSummary(credentials: [:], failures: [:])
    @Published var isLoading = false
    @Published var alert: AlertDialog? = nil
    @Published var dcApiStatus: DCApiStatus = .notDetermined
    @Published var dcApiRegisteredUuids: Set<String> = []

    private let wallet = WalletFactory.shared.instance!
    private var faceVerification: FlowWrapper<VerificationEvent>?
    private var isCompletingFaceVerification = false
    private var faceVerificationRefresh: Task<Void, Never>?

    deinit {
        faceVerificationRefresh?.cancel()
        faceVerification?.cancel()
    }

    /// Fetches the user's credentials from the wallet.
    func loadCredentials() {
        isLoading = true
        Task {
            await performLoadCredentials()
        }
    }
    
    var isDcApiEnabled: Bool {
            switch dcApiStatus {
            case .notSupported, .unsupportedOsVersion: false
            default: true
            }
        }

    /// Async version for use with SwiftUI's refreshable modifier.
    func loadCredentialsAsync() async {
        isLoading = true
        await performLoadCredentials()
    }

    @discardableResult
    private func performLoadCredentials() async -> Bool {
        defer { isLoading = false }
        do {
            let snapshot = try await Self.fetchCredentials(from: wallet)
            applyCredentials(snapshot)
            return true
        } catch {
            alert = AlertDialog(title: "Failed to load credentials", message: error.localizedDescription)
            credentialSummary = CredentialSummary(credentials: [:], failures: [:])
            return false
        }
    }

    private static func fetchCredentials(from wallet: Wallet) async throws -> (
        summary: CredentialSummary, legacy: [LegacyCredential], dcApiStatus: DCApiStatus?
    ) {
        let summary = try await wallet.getCredentials()
        try Task.checkCancellation()
        let legacy = try await wallet.getLegacyCredentials()
        try Task.checkCancellation()
        var status: DCApiStatus?
        do {
            try await wallet.registerAllCredentialsForDCApi()
            try Task.checkCancellation()
            status = try await wallet.digitalCredentialsStatus()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // DC API availability must not prevent loading wallet credentials.
        }
        try Task.checkCancellation()
        return (summary, legacy, status)
    }

    private func applyCredentials(_ snapshot: (
        summary: CredentialSummary, legacy: [LegacyCredential], dcApiStatus: DCApiStatus?
    )) {
        credentialSummary = snapshot.summary
        legacyCredentials = snapshot.legacy
        if let status = snapshot.dcApiStatus { dcApiStatus = status }
        refreshDcApiRegistrations(snapshot.summary)
    }

    private func refreshDcApiRegistrations(_ summary: CredentialSummary) {
        guard isDcApiEnabled else {
            dcApiRegisteredUuids = []
            return
        }
        var registered: Set<String> = []
        for metadata in summary.credentials.keys {
            if wallet.isCredentialRegisteredForDCApi(metadata: metadata) {
                registered.insert(metadata.uuid)
            }
        }
        dcApiRegisteredUuids = registered
    }
    
    func syncDigitalCredentials(surfacingErrors: Bool = true) async {
            do {
                try await wallet.registerAllCredentialsForDCApi()
                dcApiStatus = try await wallet.digitalCredentialsStatus()
                refreshDcApiRegistrations(credentialSummary)
            } catch {
                if surfacingErrors {
                    alert = AlertDialog(title: "Digital Credentials",
                                        message: error.localizedDescription)
                }
            }
        }

        func refreshDigitalCredentialsStatus() async {
            if let status = try? await wallet.digitalCredentialsStatus() {
                dcApiStatus = status
            }
        }

    /// Deletes a specific credential from the wallet and reloads the list.
    func deleteLegacyCredential(_ credential: LegacyCredential) {
        isLoading = true
        Task {
            do {
                try await wallet.deleteCredential(credential: credential)
                loadCredentials()  // Reload to reflect the change
            } catch {
                alert = AlertDialog(title: "Failed to delete credential", message: error.localizedDescription)
            }
            isLoading = false
        }
    }

    func deleteCredential(metadata: CredentialMetadata) {
        isLoading = true
        Task {
            do {
                try await wallet.deleteCredential(metadata: metadata)
                loadCredentials()
                refreshDcApiRegistrations(credentialSummary)
            } catch {
                alert = AlertDialog(title: "Failed to delete credential", message: error.localizedDescription)
            }
            isLoading = false
        }
    }
    
    private func unregisterFromDCApi(credentialMetaData: CredentialMetadata) {
           guard dcApiRegisteredUuids.contains(credentialMetaData.uuid) else { return }
           Task {
               do {
                   try await wallet.unregisterCredentialFromDCApi(credentialId: credentialMetaData.uuid)
                   dcApiRegisteredUuids.remove(credentialMetaData.uuid)
               } catch {
                   alert = AlertDialog(title: "Digital Credentials",
                                       message: error.localizedDescription)
               }
           }
       }

    func cancelFaceVerification() {
        guard let events = faceVerification else { return }
        faceVerification = nil
        faceVerificationRefresh?.cancel()
        faceVerificationRefresh = nil
        isCompletingFaceVerification = false
        events.cancel()
        isLoading = false
    }

    func verify(
        _ credential: LegacyCredential,
        onCredentialOffer: @escaping @MainActor (RespondableCredentialOffer) -> Void,
        onPortraitOffers: @escaping @MainActor ([PortraitOffer]) -> Void = { _ in }
    ) {
        guard faceVerification == nil else { return }
        guard credential.canVerifyFace else {
            alert = AlertDialog(title: "Not Supported", message: "Only credentials with a DTC can be verified")
            return
        }

        isLoading = true
        onPortraitOffers([]) // those of an earlier face check no longer count
        do {
            let events = try wallet.addFaceVerification(credential: credential, loginRequest: nil, options: nil)
            faceVerification = events
            events.collect { [weak self] event in
                Task { @MainActor [weak self] in
                    guard let self, self.faceVerification === events, !self.isCompletingFaceVerification else { return }
                    if let error = event as? VerificationEvent.Error {
                        cancelFaceVerification()
                        alert = AlertDialog(title: "Verification Failed", message: error.message)
                    } else if let completed = event as? VerificationEvent.Completed {
                        isCompletingFaceVerification = true
                        onPortraitOffers(completed.portraitOffers)
                        if let offer = completed.offer {
                            alert = nil
                            faceVerificationRefresh = Task { [weak self, wallet] in
                                do {
                                    let snapshot = try await Self.fetchCredentials(from: wallet)
                                    guard let self, self.faceVerification === events else { return }
                                    self.applyCredentials(snapshot)
                                    self.cancelFaceVerification()
                                    print("Face verification returned a legacy offer")
                                    onCredentialOffer(offer)
                                } catch {
                                    guard let self, self.faceVerification === events else { return }
                                    self.cancelFaceVerification()
                                    self.alert = AlertDialog(title: "Failed to load credentials", message: error.localizedDescription)
                                    self.credentialSummary = CredentialSummary(credentials: [:], failures: [:])
                                }
                            }
                        } else {
                            cancelFaceVerification()
                            print("Face verification completed without a legacy offer")
                            alert = AlertDialog(
                                title: "Verification Successful",
                                message: "You have successfully verified your identity"
                            )
                            loadCredentials()
                        }
                    } else if event is VerificationEvent.Canceled {
                        cancelFaceVerification()
                    }
                }
            } onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.faceVerification === events, !self.isCompletingFaceVerification else { return }
                    cancelFaceVerification()
                    alert = AlertDialog(title: "Error whilst verifying face", message: error.localizedDescription)
                }
            }
        } catch {
            isLoading = false
            alert = AlertDialog(title: "Couldn't start face verification", message: error.localizedDescription)
        }
    }
}

extension LegacyCredential {
    var canVerifyFace: Bool {
        claims.contains { $0.name == "com.svipe:dtc" }
    }
}
