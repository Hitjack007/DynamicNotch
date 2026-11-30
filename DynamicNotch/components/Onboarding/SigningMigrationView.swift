//
//  SigningMigrationView.swift
//  DynamicNotch
//

import SwiftUI

/// Shown once to existing users after the app's signing identity changed. Permissions were
/// already reset by `SigningMigration`, so this explains why and walks through granting each
/// one again. It can't be dismissed early: the window has no close button and the intro and
/// finish pages have no skip. Individual permissions can still be declined with "Not Now".
struct SigningMigrationView: View {
    let onFinish: () -> Void

    private struct PermissionPage {
        let kind: PermissionRequester.Kind
        let icon: String
        let title: String
        let description: String
    }

    private static let permissionPages: [PermissionPage] = [
        PermissionPage(
            kind: .camera, icon: "camera.fill", title: "Camera",
            description: "Powers the live mirror in the notch. Nothing is recorded or stored."),
        PermissionPage(
            kind: .calendar, icon: "calendar", title: "Calendar",
            description: "Shows your upcoming events in the notch."),
        PermissionPage(
            kind: .reminders, icon: "checklist", title: "Reminders",
            description: "Shows your scheduled reminders next to your events."),
        PermissionPage(
            kind: .accessibility, icon: "hand.raised.fill", title: "Accessibility",
            description: "Lets DynamicNotch replace the system volume and brightness HUDs.\n\nIf DynamicNotch is already listed in System Settings, select it and click the minus (−) button first, then allow it again."),
        PermissionPage(
            kind: .bluetooth, icon: "airpodspro", title: "Bluetooth",
            description: "Identifies your audio device so the volume HUD shows the right icon."),
        PermissionPage(
            kind: .screenRecording, icon: "record.circle", title: "Screen Recording",
            description: "Used only to read system audio levels for the spectrogram. Your screen is never recorded."),
        PermissionPage(
            kind: .fullDiskAccess, icon: "externaldrive.fill", title: "Full Disk Access",
            description: "Lets Claude Usage read your browser's session cookie.\n\nIn System Settings, remove any existing DynamicNotch entry with the minus (−) button, then add it again and return here. You'll also need to sign in to Claude and ChatGPT usage again."),
    ]

    /// Page 0 is the intro, the last page is the finish screen.
    @State private var index = 0

    private var finishIndex: Int { Self.permissionPages.count + 1 }

    var body: some View {
        ZStack {
            if index == 0 {
                intro.transition(.opacity)
            } else if index == finishIndex {
                finish.transition(.opacity)
            } else {
                let page = Self.permissionPages[index - 1]
                PermissionRequestView(
                    icon: Image(systemName: page.icon),
                    title: "Allow \(page.title)",
                    description: page.description,
                    privacyNote: "Step \(index) of \(Self.permissionPages.count)",
                    onAllow: {
                        Task {
                            await PermissionRequester.request(page.kind)
                            advance()
                        }
                    },
                    onSkip: { advance() }
                )
                .id(page.title)
                .transition(.opacity)
            }
        }
        .frame(width: 400, height: 600)
        .background(
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()
        )
    }

    private var intro: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.shield.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 70, height: 56)
                .foregroundColor(.effectiveAccent)
                .padding(.top, 32)

            Text("DynamicNotch Has a New Signature")
                .font(.title)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)

            Text("DynamicNotch is now signed and notarized by Apple under a new developer certificate. macOS treats that as a different app, so your previous permissions no longer apply.\n\nWe've reset them for you. The next few steps take about a minute and get everything working again.")
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Spacer()

            Button("Get Started") { advance() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var finish: some View {
        VStack(spacing: 20) {
            Image(systemName: "party.popper.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 70, height: 56)
                .foregroundColor(.effectiveAccent)
                .padding(.top, 32)

            Text("You're All Set")
                .font(.title)
                .fontWeight(.semibold)

            Text("Anything you skipped can be enabled later from DynamicNotch's settings. Some permissions only take effect after a restart, so DynamicNotch will relaunch now.")
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Spacer()

            Button("Finish") { onFinish() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.6)) {
            index = min(index + 1, finishIndex)
        }
    }
}
