import SwiftUI

enum FFMode: String {
    case normal = "FF Normal"
    case max = "FF Max"
    case india = "FF India"

    var icon: String {
        switch self {
        case .normal: return "scope"
        case .max: return "bolt.shield.fill"
        case .india: return "flag.fill"
        }
    }
}

struct FFModeView: View {
    let mode: FFMode
    @AppStorage private var isEnabled: Bool
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var licenseManager: LicenseManager
    @State private var patchStates = [false, false, false]
    @State private var patchOperationBusy = false
    @State private var patchMessage = "READY — SELECT A PATCH"

    init(mode: FFMode) {
        self.mode = mode
        _isEnabled = AppStorage(wrappedValue: false, "ff.mode.\(mode.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(patchNames.enumerated()), id: \.offset) { index, name in
                        patchButton(name: name, index: index)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(patchOperationBusy ? Color.orange : FFPremiumPalette.cyan)
                            .frame(width: 7, height: 7)
                        Text(patchMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(2)
                        Spacer()
                    }
                } header: {
                    Text("PATCH CONTROL")
                        .foregroundStyle(FFPremiumPalette.gold)
                } footer: {
                    Text("Tap a row to apply or restore the bundled \(mode.rawValue) patch.")
                        .foregroundStyle(.white.opacity(0.70))
                }
            }
            .navigationTitle(mode.rawValue)
            .scrollContentBackground(.hidden)
            .background(FFPremiumPalette.midnight)
            .foregroundStyle(.white)
        }
        .onAppear { syncPatchStates() }
        .onChange(of: patchStore.items.count) { _ in syncPatchStates() }
    }

    private var patchNames: [String] {
        return [
            "AIM DRAG",
            "AIMBODY",
            "AIM DRAG + ANTENA",
            "AIM NECK",
            "NECK ANTENA",
            "BODY ANTENA"
        ]
    }

    private var patchPackages: [String] {
        switch mode {
        case .normal:
            return [
                "DRAGFF.3106",
                "BODYFF.3106",
                "DRAGANTENAFF.3106",
                "AIMNECKFF.3106",
                "NECKANTENAFF.3106",
                "BODYANTENAFF.3106"
            ]
        case .max:
            return [
                "DRAGFFM-2.3106",
                "BODYFFM.3106",
                "DRAGANTENAFFM.3106",
                "AIMNECKFFM.3106",
                "NECKANTENAFFM.3106",
                "BODYANTENAFFM.3106"
            ]
        case .india:
            return [
                "DRAGFFI.3106",
                "BODYFFI.3106",
                "DRAGANTENAFFI.3106",
                "AIMNECKFFI.3106",
                "NECKANTENAFFI.3106",
                "BODYANTENAFFI.3106"
            ]
        }
    }

    private var patchSubtitle: String {
        switch mode {
        case .normal: return "FREE FIRE • NORMAL"
        case .max: return "FREE FIRE • MAX"
        case .india: return "FREE FIRE • INDIA"
        }
    }

    @ViewBuilder
    private func patchButton(name: String, index: Int) -> some View {
        let active = index < patchStates.count ? patchStates[index] : false
        Button {
            togglePatch(at: index)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: active ? "checkmark.shield.fill" : mode.icon)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(active ? FFPremiumPalette.cyan : FFPremiumPalette.violet)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(patchSubtitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FFPremiumPalette.gold.opacity(0.88))
                }

                Spacer()

                Text(active ? "ON" : "OFF")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(active ? Color.green : FFPremiumPalette.cyan)

                LiquidGlassToggle(isOn: active)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                Color.black.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        active ? FFPremiumPalette.cyan.opacity(0.55) : Color.clear,
                        lineWidth: 1
                    )
            )
            .opacity(patchOperationBusy ? 0.55 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(patchOperationBusy)
    }

    private func isPatchActive(_ packageFilename: String) -> Bool {
        patchStore.items
            .first(where: { $0.packageURL.lastPathComponent.caseInsensitiveCompare(packageFilename) == .orderedSame })
            .flatMap { DevicePatchService.latestReceipt(projectID: $0.id) } != nil
    }

    private func syncPatchStates() {
        patchStates = patchPackages.map(isPatchActive)
    }

    private func togglePatch(at index: Int) {
        guard !patchOperationBusy, index < patchPackages.count else { return }
        let packageFilename = patchPackages[index]
        let displayName = patchNames[index]

        guard let item = patchStore.items.first(where: {
            $0.packageURL.lastPathComponent.caseInsensitiveCompare(packageFilename) == .orderedSame
        }) else {
            patchMessage = "ERROR — PACKAGE NOT FOUND"
            return
        }

        let wasEnabled = patchStates[index]
        if !wasEnabled && (!licenseManager.isActive || !licenseManager.injectionAllowed) {
            patchMessage = licenseManager.isActive
                ? "INJECTION DISABLED BY API PACKAGE POLICY"
                : "ACTIVE ASTRA IOS LICENSE REQUIRED"
            return
        }

        patchOperationBusy = true
        patchMessage = "PROCESSING — \(displayName)"
        let project = item.project
        let projectID = item.id

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                if wasEnabled {
                    guard let receipt = DevicePatchService.latestReceipt(projectID: projectID) else {
                        throw PatchPackageError.invalidProject
                    }
                    try DevicePatchService.restore(receipt: receipt)
                } else {
                    guard let project else {
                        DispatchQueue.main.async {
                            patchStore.requestUnlock(for: item)
                            patchMessage = "PASSWORD REQUIRED — ENTER PACKAGE PASSWORD"
                            patchOperationBusy = false
                        }
                        return
                    }
                    _ = try DevicePatchService.apply(project: project)
                }

                DispatchQueue.main.async {
                    patchStates[index] = !wasEnabled
                    patchMessage = wasEnabled
                        ? "Restore Successful — \(displayName)"
                        : "Inject Successful — \(displayName)"
                    patchOperationBusy = false
                }
            } catch {
                DispatchQueue.main.async {
                    patchMessage = "FAILED — PATCH OPERATION FAILED"
                    patchOperationBusy = false
                }
            }
        }
    }
}

struct SkinView: View {
    @AppStorage("ff.skin.placeholder.enabled") private var isEnabled = false
    @State private var message = "SKIN SLOT EMPTY — PACKAGE NOT ADDED"

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        isEnabled = false
                        message = "SKIN SLOT EMPTY — PACKAGE NOT ADDED"
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "paintbrush.fill")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(FFPremiumPalette.violet)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("SKIN NAME")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                Text("FREE FIRE • SKIN")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(FFPremiumPalette.gold.opacity(0.88))
                            }

                            Spacer()
                            Text(isEnabled ? "ON" : "OFF")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FFPremiumPalette.cyan)
                            LiquidGlassToggle(isOn: false)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)

                    Text(message)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.72))
                } header: {
                    Text("SKIN CONTROL")
                        .foregroundStyle(FFPremiumPalette.gold)
                } footer: {
                    Text("This slot is reserved for a future skin package.")
                        .foregroundStyle(.white.opacity(0.70))
                }
            }
            .navigationTitle("Skin")
            .scrollContentBackground(.hidden)
            .background(FFPremiumPalette.midnight)
            .foregroundStyle(.white)
        }
    }
}

private struct LiquidGlassToggle: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isOn
                                    ? [FFPremiumPalette.cyan.opacity(0.72), FFPremiumPalette.violet.opacity(0.58)]
                                    : [Color.white.opacity(0.16), Color.white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .overlay {
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isOn ? 0.76 : 0.34),
                                    FFPremiumPalette.cyan.opacity(isOn ? 0.70 : 0.24)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .frame(width: 58, height: 32)

            Circle()
                .fill(.regularMaterial)
                .overlay {
                    Circle()
                        .stroke(Color.white.opacity(isOn ? 0.82 : 0.40), lineWidth: 1)
                }
                .overlay {
                    Image(systemName: isOn ? "checkmark" : "lock.fill")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(isOn ? FFPremiumPalette.deepNavy : Color.white.opacity(0.58))
                }
                .frame(width: 25, height: 25)
                .shadow(color: FFPremiumPalette.cyan.opacity(isOn ? 0.34 : 0.10), radius: 7, y: 2)
                .offset(x: isOn ? 12 : -12)
        }
        .frame(width: 58, height: 32)
        .accessibilityLabel(isOn ? "On" : "Off")
    }
}

private struct PremiumFFModeIcon: View {
    let mode: FFMode
    let isEnabled: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            FFPremiumPalette.cyan,
                            Color.white.opacity(0.82),
                            FFPremiumPalette.violet.opacity(0.68),
                            FFPremiumPalette.cyan
                        ],
                        center: .center
                    )
                )
                .frame(width: 40, height: 40)
                .shadow(color: FFPremiumPalette.cyan.opacity(isEnabled ? 0.48 : 0.20), radius: 10)

            Circle()
                .fill(Color(uiColor: .systemBackground).opacity(0.94))
                .frame(width: 35, height: 35)

            Image(systemName: mode.icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(FFPremiumPalette.gold)

            Circle()
                .stroke(Color.white.opacity(0.62), lineWidth: 1)
                .frame(width: 35, height: 35)
        }
        .scaleEffect(isEnabled ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.22), value: isEnabled)
    }
}

private struct PremiumFFToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 12)
                ZStack {
                    Capsule()
                        .fill(
                            configuration.isOn
                                ? LinearGradient(
                                    colors: [FFPremiumPalette.cyan, FFPremiumPalette.violet],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [Color.secondary.opacity(0.30), Color.secondary.opacity(0.16)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                        )
                        .frame(width: 58, height: 32)

                    Capsule()
                        .stroke(Color.white.opacity(configuration.isOn ? 0.48 : 0.20), lineWidth: 1)
                        .frame(width: 58, height: 32)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 25, height: 25)
                        .overlay {
                            Image(systemName: configuration.isOn ? "checkmark" : "lock.fill")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(configuration.isOn ? FFPremiumPalette.deepNavy : Color.secondary)
                        }
                        .shadow(color: .black.opacity(0.20), radius: 5, y: 2)
                        .offset(x: configuration.isOn ? 12 : -12)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private enum FFPremiumPalette {
    static let midnight = Color(red: 0.003, green: 0.018, blue: 0.024)
    static let deepNavy = Color(red: 0.008, green: 0.055, blue: 0.065)
    static let gold = Color(red: 0.54, green: 0.96, blue: 1.00)
    static let amber = Color(red: 0.12, green: 0.74, blue: 0.82)
    static let cyan = Color(red: 0.62, green: 1.00, blue: 1.00)
    static let violet = Color(red: 0.18, green: 0.60, blue: 0.78)
}

struct AccountView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var licenseManager: LicenseManager

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: Date(), by: 60)) { timeline in
                List {
                    Section {
                        Label("ASTRA IOS", systemImage: "person.crop.circle.fill")
                            .font(.headline)
                        LabeledContent("Status", value: licenseManager.licenseStatus)
                        if let expiry = licenseManager.expirationDate {
                            LabeledContent("Valid until", value: expiry.formatted(date: .abbreviated, time: .shortened))
                            LabeledContent("Time remaining", value: remainingValidity(until: expiry, now: timeline.date))
                        }
                    } header: {
                        Text("Account")
                            .foregroundStyle(FFPremiumPalette.cyan)
                    }

                    Section {
                        if let key = licenseManager.activeLicenseKey {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("License key")
                                    .font(.subheadline)
                                    .foregroundStyle(FFPremiumPalette.gold.opacity(0.78))
                                Text(key)
                                    .font(.system(.body, design: .monospaced))
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 2)
                        }
                        LabeledContent(
                            "Injection",
                            value: licenseManager.injectionAllowed ? "Allowed" : "Disabled"
                        )
                    } header: {
                        Text("License")
                            .foregroundStyle(FFPremiumPalette.cyan)
                    }

                    Section {
                        HStack {
                            Text(language.text("settings.current_version"))
                            Spacer()
                            Text(language.text(appState.isSupported ? "settings.supported" : "settings.unsupported"))
                                .foregroundStyle(appState.isSupported ? FFPremiumPalette.cyan : Color.red)
                        }
                        LabeledContent("Device", value: AppInfo.displayMachineName)
                        LabeledContent("iOS", value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))")
                        LabeledContent("Backend", value: SandboxAccess.backend.displayName)
                        LabeledContent("iOS 17", value: ExploitSupportPolicy.verifiedIOS17Range)
                        LabeledContent("iOS 18", value: ExploitSupportPolicy.verifiedIOS18Range)
                        LabeledContent(
                            "iOS 26",
                            value: "\(ExploitSupportPolicy.verifiedIOS26BadQueryRange) · \(ExploitSupportPolicy.verifiedIOS26WorseQueryRange)"
                        )
                        LabeledContent("iOS 27", value: ExploitSupportPolicy.verifiedIOS27Range)
                        LabeledContent(
                            "iOS 27.3",
                            value: "\(ExploitSupportPolicy.verifiedIOS27BuildGatedRange) · \(ExploitSupportPolicy.verifiedIOS27Builds.joined(separator: ", "))"
                        )
                        if let reason = appState.unsupportedMessage {
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(FFPremiumPalette.gold.opacity(0.78))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } header: {
                        Text(language.text("settings.verified_versions"))
                            .foregroundStyle(FFPremiumPalette.cyan)
                    } footer: {
                        Text(language.text("settings.supported_versions_footer"))
                            .foregroundStyle(FFPremiumPalette.gold.opacity(0.72))
                    }

                    Section {
                        Button("Remove activation", role: .destructive) {
                            licenseManager.deactivate()
                        }
                    }
                }
                .navigationTitle("Account")
                .scrollContentBackground(.hidden)
                .background(FFPremiumPalette.midnight)
                .foregroundStyle(.white)
                .tint(FFPremiumPalette.cyan)
            }
        }
    }

    private func remainingValidity(until expiry: Date, now: Date) -> String {
        let seconds = expiry.timeIntervalSince(now)
        guard seconds > 0 else { return "Expired" }

        let totalMinutes = Int(seconds / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return "\(days) day\(days == 1 ? "" : "s") \(hours) hour\(hours == 1 ? "" : "s") remaining"
        }
        if hours > 0 {
            return "\(hours) hour\(hours == 1 ? "" : "s") \(minutes) minute\(minutes == 1 ? "" : "s") remaining"
        }
        return "\(max(minutes, 1)) minute\(minutes == 1 ? "" : "s") remaining"
    }
}
