import AppKit
import SwiftUI

enum PanelSection: CaseIterable, Identifiable {
    case overview, live, models, history
    var id: Self { self }
    var title: String {
        switch self {
        case .overview: L10n.tr("Overview")
        case .live: L10n.tr("Live")
        case .models: L10n.tr("Models")
        case .history: L10n.tr("History")
        }
    }
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2.fill"
        case .live: "dot.radiowaves.left.and.right"
        case .models: "cpu.fill"
        case .history: "chart.bar.fill"
        }
    }
}

/// One Liquid Glass sheet, laid out like the Control Center editor: a sidebar
/// on the left and the chosen section's tiles on the right.
struct PopoverView: View {
    @Bindable var model: AppModel
    @State private var side: SessionSide = .claude
    @State private var section: PanelSection = .overview

    private var shown: [LiveSession] { model.sessions.on(side) }
    private var shownTotals: OpenTotals { OpenTotals.make(shown) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 188)
            Divider().opacity(0.5)
            content
        }
        .frame(width: StatusBarController.panelSize.width, height: StatusBarController.panelSize.height)
        .panelSheet()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SessionSide.allCases) { item in
                SidebarRow(
                    title: item.title,
                    symbol: item == .claude ? "sparkle" : "bolt.fill",
                    color: item == .claude ? StatsPalette.accent : Color.black,
                    badge: "\(model.sessions.on(item).count)",
                    selected: item == side
                ) { side = item }
            }
            Divider().opacity(0.5).padding(.vertical, 6)
            ForEach(PanelSection.allCases) { item in
                SidebarRow(
                    title: item.title,
                    symbol: item.symbol,
                    color: Color.gray,
                    selected: item == section
                ) { section = item }
            }
            Spacer(minLength: 8)
            footer
        }
        .padding(12)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if section == .overview { group(L10n.tr("Today")) { header } }
                if section == .overview || section == .live { sessionsSection }
                if section == .overview || section == .models { modelSection }
                if section == .history {
                    group(L10n.tr("History")) {
                        HistorySection(input: side == .grok ? model.grokHistory : model.claudeHistory)
                            .tile()
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A titled block: the title sits on the sheet, outside the tiles.
    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title)
            content()
        }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        if side == .grok {
            grokHeader
        } else if let usage = model.usage {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    QuotaRing(
                        title: "5h",
                        percent: usage.fiveHour?.utilization,
                        caption: ResetClock.hourMinute(usage.fiveHour?.resetsAt).map { "↻ \($0)" }
                    )
                    QuotaRing(title: "7d", percent: usage.sevenDay?.utilization, caption: nil)
                    costTile(
                        usd: model.todayUSD,
                        lines: [L10n.tr("Open sessions %@", Money.cost(usd: shownTotals.claudeUSD, exchange: model.exchange))]
                    )
                }
                extraRow(usage.extraUsage)
            }
            .animation(.snappy, value: usage)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.status ?? L10n.tr("Account quota not read yet."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    SectionLabel(text: L10n.tr("Today"))
                    Spacer()
                    Text(Money.cost(usd: model.todayUSD, exchange: model.exchange))
                        .monospacedDigit()
                }
                signIn
            }
            .tile()
        }
    }

    private var grokHeader: some View {
        var lines = [L10n.tr("Open tokens %@", Money.tokens(shownTotals.grokTokens))]
        if shownTotals.grokUSD > 0 {
            lines.append(L10n.tr("Open sessions %@", Money.cost(usd: shownTotals.grokUSD, exchange: model.exchange)))
        }
        return HStack(alignment: .top, spacing: 12) {
            QuotaRing(
                title: "wk",
                percent: model.grokWeekly?.percent,
                caption: model.grokWeekly?.resetsAt.map {
                    "↻ \($0.formatted(date: .omitted, time: .shortened))"
                }
            )
            costTile(usd: model.grokTodayUSD, lines: lines)
        }
    }

    /// Today's spend as a wide capsule module.
    private func costTile(usd: Double, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(Money.cost(usd: usd, exchange: model.exchange))
                .font(.title2.weight(.semibold))
                .contentTransition(.numericText())
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .glassTile(Capsule())
    }

    // MARK: Sessions

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                SectionLabel(text: L10n.tr("Live"))
                let working = shown.filter { $0.isWorking() }.count
                if working > 0 {
                    Text(L10n.tr("%d working", working))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Threshold.Level.green.color)
                }
            }
            if shown.isEmpty {
                Text(L10n.tr("No %@ session open.", side.title))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .tile()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 12) {
                    ForEach(shown) { session in
                        SessionCard(session: session, exchange: model.exchange)
                    }
                }
            }
        }
    }

    // MARK: Models

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: L10n.tr("By model"))
            VStack(alignment: .leading, spacing: 8) {
            if side == .grok {
                localRollup(ModelRollup.make(shown), empty: L10n.tr("No Grok model in use."))
            } else if model.modelRows.isEmpty {
                localRollup(
                    ModelRollup.make(shown),
                    empty: L10n.tr("No weekly window per model."),
                    note: shown.isEmpty ? nil : L10n.tr("The account does not split quota by model. Below is the local usage of these sessions.")
                )
            } else {
                ForEach(model.modelRows) { row in
                    UsageMeter(
                        title: row.displayName,
                        percent: row.percent,
                        trailing: ResetClock.hourMinute(row.resetsAt).map { "↻ \($0)" },
                        live: row.live
                    )
                }
            }
            }
            .tile()
        }
    }

    @ViewBuilder
    private func localRollup(_ rows: [ModelRollup], empty: String, note: String? = nil) -> some View {
        if rows.isEmpty {
            Text(empty)
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(rows) { row in
                HStack {
                    Text(ModelMatch.displayName(row.model))
                        .lineLimit(1)
                    Spacer()
                    Text("\(row.sessions)×")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if row.costUSD > 0 {
                        Text(Money.cost(usd: row.costUSD, exchange: model.exchange))
                            .monospacedDigit()
                    }
                    if row.tokens > 0 {
                        Text(Money.tokens(row.tokens))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .font(.callout)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                if model.usage != nil, let status = model.status {
                    Text(status)
                        .lineLimit(3)
                }
                HStack(spacing: 4) {
                    if let lastUpdated = model.lastUpdated {
                        Text(lastUpdated.formatted(date: .omitted, time: .shortened))
                    }
                    if let source = model.authSource {
                        Text(source == .claudeCode ? "Claude Code" : L10n.tr("this app's login"))
                            .lineLimit(1)
                    }
                }
            }
            .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Picker("Atualizar", selection: Binding(
                    get: { model.pollingMinutes },
                    set: { model.setPolling($0) }
                )) {
                    Text(L10n.tr("%d min", 5)).tag(5)
                    Text(L10n.tr("%d min", 15)).tag(15)
                    Text(L10n.tr("%d min", 30)).tag(30)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                if model.authSource == .app {
                    signOutButton
                }
            }
            Toggle(isOn: Binding(
                get: { model.opensAtLogin },
                set: { model.setOpensAtLogin($0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.tr("Open at Login"))
                        .font(.caption.weight(.semibold))
                        .lineLimit(2)
                    Text(model.loginNote ?? (model.opensAtLogin ? L10n.tr("On") : L10n.tr("Off")))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .toggleStyle(ModuleToggleStyle(symbol: "laptopcomputer"))
            quitButton
        }
        .font(.caption)
    }

    @ViewBuilder
    private func extraRow(_ extra: ExtraUsage?) -> some View {
        if let extra, extra.isEnabled {
            HStack {
                Text(L10n.tr("Extra"))
                    .frame(width: 72, alignment: .leading)
                Text(extraLabel(extra))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .font(.callout)
        }
    }

    private func extraLabel(_ extra: ExtraUsage) -> String {
        switch (extra.usedUSD, extra.monthlyUSD) {
        case let (used?, limit?):
            return "\(Money.usd(used)) / \(Money.usd(limit))"
        case let (used?, nil):
            return Money.usd(used)
        default:
            if let percent = extra.utilization {
                return "\(Int(percent.rounded()))%"
            }
            return L10n.tr("active")
        }
    }

    @ViewBuilder
    private var signIn: some View {
        if model.awaitingBrowser {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L10n.tr("Waiting for you to authorize in the browser…"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(L10n.tr("Paste a code instead")) { model.beginManualSignIn() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        } else if model.awaitingCode {
            HStack {
                TextField("code#state", text: $model.oauthCode)
                    .textFieldStyle(.roundedBorder)
                Button("OK") {
                    Task { await model.submitCode() }
                }
                .disabled(model.busyAuth || model.oauthCode.isEmpty)
            }
        } else if model.authSource == nil {
            VStack(alignment: .leading, spacing: 8) {
                signInButton
                Button(L10n.tr("Use Claude Code's login")) { model.useClaudeCodeLogin() }
                    .disabled(model.busyAuth)
            }
        }
    }

    @ViewBuilder
    private var signInButton: some View {
        let button = Button(L10n.tr("Sign in with Claude")) { model.beginSignIn() }
            .disabled(model.busyAuth)
        if #available(macOS 26, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button
        }
    }

    @ViewBuilder
    private var signOutButton: some View {
        let button = Button(L10n.tr("Sign out")) { model.forgetAppLogin() }
        if #available(macOS 26, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.borderless)
        }
    }

    private var quitButton: some View {
        SidebarRow(title: StatusMenus.quitTitle, symbol: "power", color: Color.red, selected: false) {
            NSApplication.shared.terminate(nil)
        }
        .font(.body)
        .keyboardShortcut("q")
    }
}

/// A sidebar entry: colored icon square, title, optional count.
private struct SidebarRow: View {
    var title: String
    var symbol: String
    var color: Color
    var badge: String?
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.gradient))
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let badge {
                    Text(badge)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.12 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Control Center module: a round icon that turns solid white when on, the
/// title, and the state spelled out underneath.
private struct ModuleToggleStyle: ToggleStyle {
    var symbol: String

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.snappy) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(configuration.isOn ? StatsPalette.accent : Color.primary)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle().fill(configuration.isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.primary.opacity(0.12)))
                    )
                configuration.label
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? L10n.tr("On") : L10n.tr("Off"))
    }
}

/// One open session: model, project, state, context use and spend. Click opens
/// the project folder; Option-click opens it in the terminal.
private struct SessionCard: View {
    var session: LiveSession
    var exchange: Exchange

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let working = session.isWorking(now: context.date)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 7))
                        .foregroundStyle(working ? Threshold.Level.green.color : Color.secondary.opacity(0.5))
                        .symbolEffect(.pulse, isActive: working)
                    Text(ModelMatch.displayName(session.model))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if session.harness == .xcode {
                        Image(systemName: "hammer.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help(session.harness.title)
                            .accessibilityLabel(session.harness.title)
                    }
                    Spacer(minLength: 6)
                    if let cost = session.costUSD {
                        Text(Money.cost(usd: cost, exchange: exchange))
                            .font(.callout.monospacedDigit())
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .fixedSize()
                    } else if let tokens = session.tokens {
                        Text(L10n.tr("%@ tok", Money.tokens(tokens)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 6) {
                    Text(session.project)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(activity(working: working, now: context.date))
                        .monospacedDigit()
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let percent = session.context {
                    ContextBar(percent: percent, tokens: session.costUSD == nil ? nil : session.tokens)
                }
            }
            .tile(radius: 22, padding: 12)
        }
        .contentShape(Rectangle())
        .onTapGesture { open() }
        .help(session.cwd == nil ? "" : L10n.tr("Click opens the folder. ⌥-click opens it in the terminal."))
    }

    private func activity(working: Bool, now: Date) -> String {
        if working { return L10n.tr("working · %@", session.elapsed) }
        if let last = session.lastActivity {
            let minutes = Int(now.timeIntervalSince(last) / 60)
            let idle = minutes < 1 ? L10n.tr("now") : minutes < 60 ? L10n.tr("%d min", minutes) : L10n.tr("%d h", minutes / 60)
            return L10n.tr("idle %1$@ · %2$@", idle, session.elapsed)
        }
        return session.elapsed
    }

    private func open() {
        guard let cwd = session.cwd else { return }
        let folder = URL(fileURLWithPath: cwd, isDirectory: true)
        guard NSEvent.modifierFlags.contains(.option) else {
            NSWorkspace.shared.open(folder)
            return
        }
        let terminals = ["com.github.wez.wezterm", "com.mitchellh.ghostty", "com.googlecode.iterm2", "com.apple.Terminal"]
        guard let app = terminals.lazy.compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }).first else {
            NSWorkspace.shared.open(folder)
            return
        }
        NSWorkspace.shared.open([folder], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Context use with the statusline's context bands (yellow at 55, red at 75).
private struct ContextBar: View {
    var percent: Double
    var tokens: Int?

    var body: some View {
        HStack(spacing: 6) {
            Text("ctx")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            MeterTrack(percent: percent, color: Threshold.contextLevel(percent).color)
            Text("\(Int(percent.rounded()))%")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Threshold.contextLevel(percent).color)
                .contentTransition(.numericText())
            if let tokens {
                Text(Money.tokens(tokens))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

/// A quota window as a ring, the way the statusline shows 5h and 7d.
private struct QuotaRing: View {
    var title: String
    var percent: Double?
    var caption: String?

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.18), lineWidth: 5)
                if let percent {
                    Circle()
                        .trim(from: 0, to: CGFloat(min(max(percent, 0), 100)) / 100)
                        .stroke(
                            Threshold.level(percent).color.gradient,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: Threshold.level(percent).color.opacity(0.45), radius: 3)
                }
                VStack(spacing: -1) {
                    Text(percent.map { "\(Int($0.rounded()))" } ?? "—")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(title)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 58, height: 58)
            .frame(width: 76, height: 76)
            .glassTile(Circle())
            Text(caption ?? " ")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .animation(.snappy, value: percent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percent.map { L10n.tr("%1$@ %2$d percent", title, Int($0.rounded())) } ?? L10n.tr("%@, no reading", title))
    }
}

private struct UsageMeter: View {
    var title: String
    var percent: Double?
    var trailing: String?
    var live: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if live {
                    Circle()
                        .fill(Threshold.Level.green.color)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .lineLimit(1)
                Spacer()
                if let percent {
                    Text("\(Int(percent.rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(Threshold.level(percent).color)
                        .contentTransition(.numericText())
                } else {
                    Text("—")
                        .foregroundStyle(.tertiary)
                }
                if let trailing {
                    Text(trailing)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.callout)
            MeterTrack(percent: percent, color: percent.map { Threshold.level($0).color } ?? .clear)
        }
    }
}

private struct MeterTrack: View {
    var percent: Double?
    var color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                if let percent {
                    Capsule()
                        .fill(color.gradient)
                        .frame(width: geo.size.width * CGFloat(min(max(percent, 0), 100)) / 100)
                }
            }
        }
        .frame(height: 5)
        .animation(.snappy, value: percent)
    }
}

private struct SectionLabel: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

private extension View {
    /// The single sheet behind the whole panel.
    @ViewBuilder
    func panelSheet() -> some View {
        let shape = RoundedRectangle(cornerRadius: StatusBarController.panelCornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            self.clipShape(shape).glassEffect(.regular, in: shape)
        } else {
            self.background(.regularMaterial, in: shape).clipShape(shape)
        }
    }

    /// A module on the sheet. Clear glass, so it reads as a lens on the sheet
    /// instead of a second frosted slab.
    @ViewBuilder
    func glassTile(_ shape: some Shape) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.clear, in: shape)
        } else {
            self.background(Color.primary.opacity(0.07), in: shape)
        }
    }

    func tile(radius: CGFloat = 24, padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassTile(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
