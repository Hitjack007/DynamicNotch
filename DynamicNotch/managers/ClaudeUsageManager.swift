//
//  ClaudeUsageManager.swift
//  DynamicNotch
//

import Defaults
import Foundation
import SwiftUI

@MainActor
final class ClaudeUsageManager: ObservableObject {
    static let shared = ClaudeUsageManager()

    enum AuthState: Equatable {
        case unauthenticated
        case authenticated
        case expired
        case error(String)
    }

    @Published var authState: AuthState = .unauthenticated
    @Published var usagePercent: Double = 0      // 0.0–1.0
    @Published var limitKind: String = ""        // "Session", "Weekly", etc.
    @Published var windowResetsAt: Date?
    @Published var lastFetched: Date?
    @Published var isAuthenticating: Bool = false
    // Weekly (7-day) limit, shown alongside the session limit. nil when the plan has none.
    @Published var weeklyPercent: Double?        // 0.0–1.0
    @Published var weeklyResetsAt: Date?
    @Published var availableLimitGroups: [String] = []  // debug: all group names from last response
    // Set when a fetch fails or answers with something unexpected. Without this
    // a changed endpoint renders as a confident 0% forever.
    @Published var lastError: String?

    var isAuthenticated: Bool { authState == .authenticated }
    var hasError: Bool { lastError != nil }

    var timeUntilReset: String {
        guard let date = windowResetsAt else { return "--" }
        let remaining = date.timeIntervalSince(Date())
        guard remaining > 0 else { return "Resetting…" }
        let h = Int(remaining) / 3600
        let m = (Int(remaining) % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    var timeUntilWeeklyReset: String {
        guard let date = weeklyResetsAt else { return "--" }
        let remaining = date.timeIntervalSince(Date())
        guard remaining > 0 else { return "Resetting…" }
        let d = Int(remaining) / 86400
        let h = (Int(remaining) % 86400) / 3600
        let m = (Int(remaining) % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    var compactTimeUntilReset: String {
        guard let date = windowResetsAt else { return "--" }
        let remaining = date.timeIntervalSince(Date())
        guard remaining > 0 else { return "0m" }
        if remaining >= 3600 {
            return "\(Int(ceil(remaining / 3600)))h"
        } else {
            return "\(max(1, Int(ceil(remaining / 60))))m"
        }
    }

    private init() {
        if KeychainHelper.load(account: "claude.sessionKey") != nil {
            authState = .authenticated
        }
        // Polling is owned by AIUsageCoordinator.
    }

    // MARK: - Auth

    func authenticate() async {
        isAuthenticating = true
        defer { isAuthenticating = false }

        let browser = Defaults[.claudePreferredBrowser]
        guard let sessionKey = findSessionKey(for: browser) else {
            authState = .error("Cookie not found. Log into claude.ai in your browser first.")
            return
        }

        guard KeychainHelper.save(sessionKey, account: "claude.sessionKey") else {
            authState = .error("Could not save the session key to the Keychain.")
            return
        }
        KeychainHelper.delete(account: "claude.orgID")

        // Prefer the org ID from cookies — avoids an unverified API round-trip
        if let orgID = findCookie(named: "lastActiveOrg", for: browser), !orgID.isEmpty {
            if KeychainHelper.save(orgID, account: "claude.orgID") {
                authState = .authenticated
            } else {
                authState = .error("Could not save organization info to the Keychain.")
            }
        } else {
            await discoverOrgID(sessionKey: sessionKey)
        }
    }

    func reauthenticate() async {
        KeychainHelper.delete(account: "claude.sessionKey")
        KeychainHelper.delete(account: "claude.orgID")
        authState = .unauthenticated
        usagePercent = 0
        limitKind = ""
        windowResetsAt = nil
        weeklyPercent = nil
        weeklyResetsAt = nil
        lastError = nil
        await authenticate()
    }

    func authenticateManually(sessionKey: String) async {
        let trimmed = sessionKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        guard KeychainHelper.save(trimmed, account: "claude.sessionKey") else {
            authState = .error("Could not save the session key to the Keychain.")
            return
        }
        KeychainHelper.delete(account: "claude.orgID")
        await discoverOrgID(sessionKey: trimmed)
    }

    func refreshNow() async {
        guard let sessionKey = KeychainHelper.load(account: "claude.sessionKey") else {
            authState = .unauthenticated
            return
        }
        if let orgID = KeychainHelper.load(account: "claude.orgID") {
            await fetchUsage(sessionKey: sessionKey, orgID: orgID)
        } else {
            await discoverOrgID(sessionKey: sessionKey)
            if let orgID = KeychainHelper.load(account: "claude.orgID") {
                await fetchUsage(sessionKey: sessionKey, orgID: orgID)
            }
        }
    }

    // MARK: - API

    private func discoverOrgID(sessionKey: String) async {
        guard let url = URL(string: "https://claude.ai/api/organizations") else { return }
        var req = URLRequest(url: url)
        decorate(&req, sessionKey: sessionKey)

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                AppLogger.aiUsage.error("Claude discoverOrgID: response was not an HTTPURLResponse")
                return
            }
            guard http.statusCode != 401 else {
                AppLogger.auth.notice("Claude discoverOrgID: session expired (401)")
                authState = .expired
                return
            }
            guard http.statusCode == 200 else {
                AppLogger.aiUsage.error("Claude discoverOrgID: unexpected status \(http.statusCode)")
                return
            }

            // Handles both [{id: "..."}, ...] and [{uuid: "..."}, ...] shapes
            if let orgs = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
               let first = orgs.first,
               let id = (first["id"] ?? first["uuid"]) as? String
            {
                if KeychainHelper.save(id, account: "claude.orgID") {
                    AppLogger.auth.notice("Claude: authenticated, org ID discovered")
                    authState = .authenticated
                } else {
                    AppLogger.keychain.error("Claude discoverOrgID: failed to save org ID to Keychain")
                    authState = .error("Could not save organization info to the Keychain.")
                }
            } else {
                AppLogger.aiUsage.error("Claude discoverOrgID: could not parse org info from response")
                authState = .error("Could not parse org info from Claude API response.")
            }
        } catch {
            AppLogger.aiUsage.error("Claude discoverOrgID: request failed, \(type(of: error))")
            authState = .error(error.localizedDescription)
        }
    }

    private func fetchUsage(sessionKey: String, orgID: String) async {
        guard let url = URL(string: "https://claude.ai/api/organizations/\(orgID)/usage") else { return }
        var req = URLRequest(url: url)
        decorate(&req, sessionKey: sessionKey)

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                AppLogger.aiUsage.error("Claude fetchUsage: response was not an HTTPURLResponse")
                lastError = "Unexpected response from Claude."
                return
            }
            guard http.statusCode != 401 else {
                AppLogger.auth.notice("Claude fetchUsage: session expired (401)")
                authState = .expired
                return
            }
            guard http.statusCode == 200 else {
                AppLogger.aiUsage.error("Claude fetchUsage: unexpected status \(http.statusCode)")
                lastError = "Claude returned HTTP \(http.statusCode)."
                return
            }
            parseUsage(data)
            lastFetched = Date()
            lastError = nil
            authState = .authenticated
        } catch {
            // Keep last-good data on transient network errors, but stop
            // presenting it as a live reading.
            AppLogger.aiUsage.error("Claude fetchUsage: request failed, \(type(of: error))")
            lastError = error.localizedDescription
        }
    }

    private func parseUsage(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            AppLogger.aiUsage.error("Claude parseUsage: response was not valid JSON")
            return
        }

        // The API has returned timestamps both with ("...:00.123+00:00") and without
        // ("...:00+00:00") fractional seconds. A formatter set to one form rejects the
        // other, which silently blanked every reset time, so accept either. Epoch
        // numbers (seconds or milliseconds) are accepted too in case the format changes.
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plainFormatter = ISO8601DateFormatter()
        plainFormatter.formatOptions = [.withInternetDateTime]

        func parseDate(_ value: Any?) -> Date? {
            switch value {
            case let string as String:
                let trimmed = string.trimmingCharacters(in: .whitespaces)
                if let date = fractionalFormatter.date(from: trimmed) ?? plainFormatter.date(from: trimmed) {
                    return date
                }
                if let epoch = Double(trimmed) { return parseDate(epoch) }
                AppLogger.aiUsage.error("Claude parseUsage: unrecognised reset time format")
                return nil
            case let number as NSNumber:
                let epoch = number.doubleValue
                guard epoch > 0 else { return nil }
                // Values this large are milliseconds since 1970.
                return Date(timeIntervalSince1970: epoch > 1e11 ? epoch / 1000 : epoch)
            default:
                return nil
            }
        }

        // JSON numbers may arrive as Int, Double, or a numeric string — handle all.
        func number(_ value: Any?) -> Double? {
            switch value {
            case let n as NSNumber: return n.doubleValue
            case let s as String: return Double(s)
            default: return nil
            }
        }

        // Top-level buckets double as a fallback when a `limits` entry lacks a usable reset time.
        let fiveHourBucket = json["five_hour"] as? [String: Any]
        let sevenDayBucket = json["seven_day"] as? [String: Any]

        // The `limits` array is the authoritative source — each entry has `percent` (0–100),
        // `resets_at`, `group` ("session"/"weekly"), and `is_active`.
        if let limits = json["limits"] as? [[String: Any]], !limits.isEmpty {
            availableLimitGroups = limits.compactMap { $0["group"] as? String }

            func pctValue(_ d: [String: Any]) -> Double {
                number(d["percent"]) ?? number(d["utilization"]) ?? 0
            }

            // Always prefer the 5-hour session limit regardless of is_active —
            // is_active just marks the currently binding constraint, not what to display.
            // Fall back to highest-percent limit when no session-type entry exists.
            let sessionKeywords = ["session", "five", "hour"]
            let best = limits.first {
                let g = ($0["group"] as? String ?? "").lowercased()
                return sessionKeywords.contains { g.contains($0) }
            } ?? limits.max { pctValue($0) < pctValue($1) }

            if let limit = best {
                usagePercent = min(pctValue(limit) / 100.0, 1.0)
                limitKind = (limit["group"] as? String ?? "")
                    .replacingOccurrences(of: "_", with: " ")
                    .capitalized
                let isSession = sessionKeywords.contains {
                    (limit["group"] as? String ?? "").lowercased().contains($0)
                }
                windowResetsAt = parseDate(limit["resets_at"])
                    ?? (isSession ? parseDate(fiveHourBucket?["resets_at"]) : nil)
            }

            // Weekly limit, if the plan has one. Cleared when absent so a stale
            // reading never lingers after the plan changes.
            let weeklyKeywords = ["week", "seven"]
            let weekly = limits.first {
                let g = ($0["group"] as? String ?? "").lowercased()
                return weeklyKeywords.contains { g.contains($0) }
            }
            if let weekly {
                weeklyPercent = min(pctValue(weekly) / 100.0, 1.0)
                weeklyResetsAt = parseDate(weekly["resets_at"]) ?? parseDate(sevenDayBucket?["resets_at"])
            } else {
                weeklyPercent = nil
                weeklyResetsAt = nil
            }
        } else {
            // Fallback: read five_hour or seven_day directly
            if let week = sevenDayBucket, let pct = number(week["utilization"]) {
                weeklyPercent = min(pct / 100.0, 1.0)
                weeklyResetsAt = parseDate(week["resets_at"])
            } else {
                weeklyPercent = nil
                weeklyResetsAt = nil
            }
            let bucket = fiveHourBucket ?? sevenDayBucket
            if let pct = number(bucket?["utilization"]) {
                usagePercent = min(pct / 100.0, 1.0)
            }
            if let reset = parseDate(bucket?["resets_at"]) {
                windowResetsAt = reset
            }
        }
    }

    private func decorate(_ req: inout URLRequest, sessionKey: String) {
        req.setValue("sessionKey=\(sessionKey)", forHTTPHeaderField: "Cookie")
        req.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        req.setValue("https://claude.ai", forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
    }

    // MARK: - Cookie harvesting

    private func findSessionKey(for browser: AIBrowserPreference) -> String? {
        findCookie(named: "sessionKey", for: browser)
    }

    private func findCookie(named name: String, for browser: AIBrowserPreference) -> String? {
        switch browser {
        case .auto:
            return SafariCookieReader.findCookie(named: name)
                ?? ChromeCookieReader.findCookie(named: name, variant: .chrome)
                ?? ChromeCookieReader.findCookie(named: name, variant: .brave)
                ?? ChromeCookieReader.findCookie(named: name, variant: .edge)
        case .safari:
            return SafariCookieReader.findCookie(named: name)
        case .chrome:
            return ChromeCookieReader.findCookie(named: name, variant: .chrome)
        case .brave:
            return ChromeCookieReader.findCookie(named: name, variant: .brave)
        case .edge:
            return ChromeCookieReader.findCookie(named: name, variant: .edge)
        }
    }
}

extension ClaudeUsageManager: AIUsageSource {
    var displayName: String { "Claude" }
}
