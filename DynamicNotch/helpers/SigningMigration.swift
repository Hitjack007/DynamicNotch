//
//  SigningMigration.swift
//  DynamicNotch
//

import Foundation
import Security

/// macOS ties privacy permissions (TCC) and Keychain access to an app's code signature.
/// When the signing team changes, the old grants either stop working while still showing
/// as enabled in System Settings, or macOS keeps re-prompting. This detects that change on
/// launch, wipes the stale grants once, and flags that the user must be walked through
/// granting everything again (see `SigningMigrationView`).
enum SigningMigration {
    private static let teamKey = "signingMigration.lastTeamID"
    private static let pendingKey = "signingMigration.walkthroughPending"

    /// Bundle IDs that hold their own permissions: the app and its XPC helper (Accessibility).
    private static let bundleIDs = [
        "com.mark.dynamicnotch",
        "com.mark.dynamicnotch.DynamicNotchXPCHelper",
    ]

    /// Keychain accounts written by `KeychainHelper` under the old signature.
    private static let keychainAccounts = [
        "claude.sessionKey", "claude.orgID",
        "chatgpt.accessToken", "chatgpt.sessionToken",
    ]

    /// True until the user has finished (or been through) the re-grant walkthrough.
    static var walkthroughPending: Bool {
        UserDefaults.standard.bool(forKey: pendingKey)
    }

    static func markWalkthroughComplete() {
        UserDefaults.standard.set(false, forKey: pendingKey)
    }

    /// Call once, early in launch. Resets permissions when the signing team differs from the
    /// one this install last ran under. Fresh installs only record the current team.
    static func runIfNeeded(isFreshInstall: Bool) {
        let current = currentTeamID()
        let stored = UserDefaults.standard.string(forKey: teamKey)
        guard stored != current else { return }

        // Record first so a crash mid-reset can't reset again on the next launch and wipe
        // grants the user has already re-made.
        UserDefaults.standard.set(current, forKey: teamKey)

        if isFreshInstall {
            AppLogger.permissions.notice("Signing team recorded for fresh install: \(current)")
            return
        }

        AppLogger.permissions.notice("Signing team changed (\(stored ?? "unrecorded") -> \(current)); resetting permissions")
        resetAllPermissions()
        UserDefaults.standard.set(true, forKey: pendingKey)
    }

    /// Wipes every TCC grant for the app and helper, plus stale Keychain credentials.
    static func resetAllPermissions() {
        for bundleID in bundleIDs {
            let status = runTCCUtil(bundleID: bundleID)
            AppLogger.permissions.notice("tccutil reset All \(bundleID): exit \(status)")
        }
        for account in keychainAccounts {
            KeychainHelper.delete(account: account)
        }
    }

    private static func runTCCUtil(bundleID: String) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "All", bundleID]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            AppLogger.permissions.error("tccutil failed to launch, \(type(of: error))")
            return -1
        }
    }

    /// The running binary's Team ID, or "none" when ad-hoc signed (local/unsigned builds).
    static func currentTeamID() -> String {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return "none" }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return "none" }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let team = dict[kSecCodeInfoTeamIdentifier as String] as? String
        else { return "none" }
        return team
    }
}
