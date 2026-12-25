import ServiceManagement
import SwiftUI

enum FirstSessionOnboarding {
    static let dismissedKey = "TimePocket.firstSessionTipDismissed"

    static func isDismissed(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: dismissedKey)
    }

    static func saveDismissed(_ dismissed: Bool, to defaults: UserDefaults = .standard) {
        defaults.set(dismissed, forKey: dismissedKey)
    }

    static func isLoginConfigured(_ status: SMAppService.Status) -> Bool {
        status == .enabled || status == .requiresApproval
    }

    static func shouldShow(
        dismissed: Bool,
        recoveryActive: Bool,
        hasCompletedSession: Bool,
        loginEnabled: Bool,
        hasPanelShortcut: Bool
    ) -> Bool {
        !dismissed && !recoveryActive && hasCompletedSession && (!loginEnabled || !hasPanelShortcut)
    }
}

struct FirstSessionTipCard: View {
    @ObservedObject var store: FocusStore
    @Binding var loginStatus: SMAppService.Status
    @Environment(\.colorSchemeContrast) private var contrast

    private var loginEnabled: Bool {
        FirstSessionOnboarding.isLoginConfigured(loginStatus)
    }

    private var needsPanelShortcut: Bool {
        store.ledger.shortcuts["panel"] == nil
    }

    var body: some View {
        let _ = store.language
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(L10n.firstSessionTipTitle)
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button {
                    store.dismissFirstSessionTip()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.close)
                .accessibilityLabel(L10n.close)
                .accessibilityIdentifier("onboarding.tip.dismiss")
            }

            Text(L10n.firstSessionTipBody)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 6) {
                if !loginEnabled {
                    Button {
                        enableOpenAtLogin()
                    } label: {
                        Label(L10n.enableOpenAtLogin, systemImage: "power")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.small)
                    .panelAction(prominent: true)
                    .accessibilityIdentifier("onboarding.tip.openAtLogin")
                }

                if needsPanelShortcut {
                    Button {
                        store.openShortcuts()
                    } label: {
                        Label(L10n.setPanelShortcut, systemImage: "keyboard")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.small)
                    .panelAction(prominent: loginEnabled)
                    .accessibilityIdentifier("onboarding.tip.panelShortcut")
                }
            }
        }
        .padding(10)
        .background(
            Color.primary.opacity(contrast == .increased ? 0.09 : 0.05),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(contrast == .increased ? 0.28 : 0.11), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private func enableOpenAtLogin() {
        do {
            try SMAppService.mainApp.register()
        } catch {
            store.message = error.localizedDescription
        }
        loginStatus = SMAppService.mainApp.status
        if FirstSessionOnboarding.isLoginConfigured(loginStatus) && !needsPanelShortcut {
            store.dismissFirstSessionTip()
        }
    }
}
