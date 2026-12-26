import Combine
import SwiftUI
import NfcraftKit

/// The one screen: what is happening on the coloured paper, the link below it,
/// and one thing to do next within reach of the thumb.
struct MainView: View {
    enum Page: String, Identifiable {
        case editor, recent, guide, labels, transfer, privacy
        var id: String { rawValue }
    }

    @EnvironmentObject private var bench: Workbench
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.openURL) private var openURL
    @State private var page: Page?
    @State private var pastedDraft: String?
    /// A page is up, or still on its way down. A question waits for it.
    @State private var covered = false
    @State private var showingDetails = false
    @StateObject private var clipboard = Clipboard()

    private var large: Bool { textSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { window in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 0) {
                        // The whole window, so the drawing keeps its size when the dock grows.
                        stage(height: window.size.height + window.safeAreaInsets.top + window.safeAreaInsets.bottom)
                            .id("top")
                        panel.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
                            .frame(maxWidth: 560)
                    }
                }
                .onChange(of: bench.scene) { _ in
                    showingDetails = false
                    withAnimation(.easeOut(duration: 0.2)) { scroller.scrollTo("top", anchor: .top) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .background(Color.cream.ignoresSafeArea())
        .overlay(alignment: .top) {
            // Scrolled content passes under the clock, not through it.
            Color.clear.frame(height: 0)
                .background(Color(bench.scene.ground.color).ignoresSafeArea(edges: .top))
        }
        .overlay(alignment: .bottom) { toast }
        .onChange(of: page) { if $0 != nil { covered = true } }
        .sheet(item: $page, onDismiss: {
            pastedDraft = nil
            covered = false
        }) { page in
            Group {
                switch page {
                case .editor: LinkEditor(draft: pastedDraft ?? bench.link)
                case .recent: RecentPage()
                case .guide: GuidePage()
                case .labels: LabelsPage()
                case .transfer: TransferPage()
                case .privacy: PrivacyPage()
                }
            }
            .environmentObject(bench)
            .tint(.forest)
            .preferredColorScheme(.light)
        }
        .alert(askTitle, isPresented: asking, presenting: bench.ask) { ask in
            switch ask {
            case .replace(let permit):
                Button(words("cancel"), role: .cancel) {}
                Button(words("replace_confirm"), role: .destructive) { bench.replace(permit) }
            case .leaveUnfinished(let link, let toRead):
                Button(words("keep_link"), role: .cancel) {}
                Button(words("change_link"), role: .destructive) { bench.leaveUnfinished(link, toRead: toRead) }
            }
        } message: { ask in
            if case .replace = ask { Text(words("replace_body")) } else { Text(words("unfinished_body")) }
        }
    }

    private var asking: Binding<Bool> {
        Binding { bench.ask != nil && !covered } set: { if !$0 { bench.ask = nil } }
    }

    private var askTitle: String {
        if case .replace? = bench.ask { return words("replace_title") }
        return words("unfinished_title")
    }

    // MARK: Stage

    private func stage(height: CGFloat) -> some View {
        // On a small iPhone the picture gives way to what came of the card.
        let small = height < 700
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("nfcraft").voice(.bold, 24).foregroundColor(.forest).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { page = .guide } label: { Image(systemName: "questionmark.circle") }
                    .accessibilityLabel(words("help_title"))
                Menu {
                    Button { page = .labels } label: { Label(words("labels_title"), systemImage: "printer") }
                    Button { page = .transfer } label: { Label(words("transfer_links"), systemImage: "arrow.left.arrow.right") }
                    Button { page = .privacy } label: { Label(words("privacy_title"), systemImage: "hand.raised") }
                    Button { mail() } label: { Label(words("email_support"), systemImage: "envelope") }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(words("more_title"))
            }
            .font(.system(size: 21, weight: .semibold))
            .buttonStyle(IconButton())
            .foregroundColor(.forest)
            .disabled(bench.busy)
            .padding(.leading, 20).padding(.trailing, 8)

            StageView(scene: bench.scene, face: bench.faceOnStage, slip: bench.slip, progress: fraction)
                .frame(height: large ? 120 : small ? 150 : min(260, height * 0.25))
                .zIndex(-1)

            VStack(spacing: 5) {
                Text(bench.title).voice(.bold, 30).lineSpacing(-2)
                Text(bench.message).voice(.body, 17).lineSpacing(2)
            }
            .foregroundColor(.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 480, minHeight: small ? 0 : 92, alignment: .top)
            .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, small ? 24 : 30)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("status")
        }
        .frame(maxWidth: .infinity)
        .background { Ground(color: bench.scene.ground.color) }
    }

    private var fraction: Double {
        bench.progress.total == 0 ? 0 : Double(bench.progress.done) / Double(bench.progress.total)
    }

    // MARK: The link and what came of it

    private var panel: some View {
        VStack(spacing: 6) {
            LinkTag(edit: { edit() })
            if let held = bench.heldLink {
                row {
                    Button(words("open_link")) { if let url = URL(string: held) { openURL(url) } }
                    Button(words("copy_link")) {
                        UIPasteboard.general.string = held
                        bench.toast = words("link_copied")
                    }
                    ShareLink(item: held) { Text(words("share_link")) }
                }
            }
            if !bench.proven.isEmpty && !bench.readOnly {
                VStack(spacing: 2) {
                    LanternString(faces: bench.proven.map { LinkFace(link: $0.link) })
                    Text(words(bench.proven.count == 1 ? "cards_done_one" : "cards_done_other", bench.proven.count))
                        .voice(.bold, 15).foregroundColor(.ink)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 4)
            }
            if bench.heldLink == nil && !deciding {
                row {
                    if clipboard.hasText && bench.scene != .noLink { PasteLink { paste($0) } }
                    if !bench.recent.entries.isEmpty {
                        Button { page = .recent } label: { Label(words("recent_button"), systemImage: "clock.arrow.circlepath") }
                    }
                }
            }
            if let outcome = bench.outcome, !bench.scene.isHolding, !bench.scene.isSeeking {
                Button(words("details")) { withAnimation(.easeOut(duration: 0.18)) { showingDetails.toggle() } }
                    .buttonStyle(QuietButton())
                    .accessibilityAddTraits(showingDetails ? .isSelected : [])
                if showingDetails { Facts(outcome: outcome) }
            }
        }
        .disabled(bench.busy)
    }

    /// One decision at a time: changing the link waits until this one is made.
    private var deciding: Bool { [.unfamiliar, .hiddenData, .waitSame, .tooLong].contains(bench.scene) }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
        return layout { content() }
            .buttonStyle(QuietButton())
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The next step

    private struct Step {
        let words: String
        var symbol: String?
        let work: () -> Void
    }

    private var dock: some View {
        VStack(spacing: 8) {
            if bench.scene == .noLink && clipboard.hasText {
                PasteLink(filled: true) { paste($0) }
                    .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
            }
            if let step = primary {
                Button(action: step.work) {
                    if let symbol = step.symbol { Label(step.words, systemImage: symbol) } else { Text(step.words) }
                }
                .buttonStyle(PrimaryButton())
                .accessibilityIdentifier("primary")
            }
            if let step = quiet {
                Button(step.words, action: step.work).buttonStyle(QuietButton())
                    .accessibilityIdentifier("quiet")
            }
            ModeSwitch()
        }
        .disabled(bench.busy)
        .frame(maxWidth: 520)
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            Color.cream.ignoresSafeArea()
                .overlay(alignment: .top) {
                    LinearGradient(colors: [.cream.opacity(0), .cream], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14).offset(y: -14)
                }
        }
    }

    /// At most one filled button.
    private var primary: Step? {
        func card(_ key: String) -> Step {
            Step(words: words(key), symbol: "wave.3.right", work: bench.begin)
        }
        let again = Step(words: words("hold_again"), symbol: "wave.3.right", work: bench.again)
        switch bench.scene {
        case .noLink: return clipboard.hasText ? nil : Step(words: words("type_link"), work: { edit() })
        case .noNFC: return nil
        case .readyWrite, .seekWrite, .waitSame, .checking, .writing, .proving, .weak:
            return card(bench.readOnly ? "read_card" : "write_card")
        case .readyRead, .seekRead:
            if bench.newLink { return Step(words: words("switch_to_write"), work: { bench.choose(readOnly: false) }) }
            return card("read_card")
        case .written, .finished, .already, .setAside, .asideChanged: return card("write_another")
        case .moved, .movedReading, .partial, .stillPartial, .unconfirmed: return again
        case .otherCard where bench.finishing: return again
        case .readLink: return Step(words: words("use_this_link"), work: useHeldLink)
        case .readBlank: return Step(words: words("switch_to_write"), work: { bench.choose(readOnly: false) })
        case .readUnknown: return card("read_another")
        case .unfamiliar, .hiddenData: return Step(words: words("replace_card"), work: bench.askToReplace)
        case .tooLong: return Step(words: words("link_edit_action"), work: { edit() })
        case .otherCard, .protected, .unsupported, .problem: return card("try_another")
        }
    }

    private var quiet: Step? {
        switch bench.scene {
        case .noLink where clipboard.hasText: return Step(words: words("type_link"), work: { edit() })
        case .readyRead where bench.newLink: return Step(words: words("read_card"), work: bench.begin)
        case .readLink, .readBlank: return Step(words: words("read_another"), work: bench.begin)
        case .unfamiliar, .hiddenData: return Step(words: words("leave_card"), work: bench.rest)
        case .tooLong: return Step(words: words("try_another"), work: bench.begin)
        case .unsupported: return Step(words: words("which_cards"), work: { page = .guide })
        case .partial, .stillPartial, .unconfirmed: return Step(words: words("try_another"), work: bench.begin)
        case .otherCard where bench.finishing: return Step(words: words("try_another"), work: bench.begin)
        default: return nil
        }
    }

    // MARK: Doing it

    private func edit(_ draft: String? = nil) {
        guard !bench.busy else { return }
        pastedDraft = draft
        page = .editor
    }

    private func paste(_ raw: String) {
        // Never search a paragraph for a link: what was copied must be the link.
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            bench.toast = words("paste_nothing")
        } else if text.utf16.count > 2048 || text.contains(where: \.isWhitespace) {
            bench.toast = words("paste_extra")
        } else if Ndef.problem(LinkInput.tidy(text)) != nil {
            edit(text)
        } else {
            bench.set(link: LinkInput.tidy(text))
        }
    }

    private func useHeldLink() {
        guard let held = bench.heldLink else { return }
        bench.set(link: held, toRead: true)
    }

    /// Opens the person's own mail app; never attaches a card, a link or an ID.
    private func mail() {
        guard let url = URL(string: "mailto:\(words("support_email"))?subject=nfcraft%20feedback") else { return }
        openURL(url) { opened in
            if !opened { bench.toast = words("email_unavailable", words("support_email")) }
        }
    }

    @ViewBuilder private var toast: some View {
        if let text = bench.toast {
            Text(text)
                .voice(.body, 16).foregroundColor(.cream)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.ink))
                .padding(.horizontal, 24).padding(.bottom, 170)
                .transition(.opacity)
                .onTapGesture { bench.toast = nil }
                .task(id: text) {
                    UIAccessibility.post(notification: .announcement, argument: text)
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    if !Task.isCancelled { bench.toast = nil }
                }
        }
    }
}

private struct IconButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width: 48, height: 52).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// The paper tag with the link on it; a tap opens the editor.
private struct LinkTag: View {
    @EnvironmentObject private var bench: Workbench
    let edit: () -> Void

    var body: some View {
        let held = bench.heldLink
        let shown = held ?? bench.link
        let label = words(held != nil ? "link_label_held" : bench.readOnly ? "link_label_read" : "link_label")
        Button(action: edit) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).voice(.body, 14).foregroundColor(.soft)
                    if shown.isEmpty {
                        Text(words("link_empty")).voice(.body, 16).foregroundColor(.ink)
                    } else {
                        address(shown).foregroundColor(.ink)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !shown.isEmpty { FacePicture(link: shown, width: 46) }
            }
            .padding(.leading, 42).padding(.trailing, 14).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background { TagPaper() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Not `disabled`, which would fade the very link that was just read.
        .allowsHitTesting(held == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + ". " + (shown.isEmpty ? words("link_empty") : shown))
        .accessibilityHint(held == nil ? words("link_edit_action") : "")
        .accessibilityAddTraits(held == nil ? .isButton : [])
        .accessibilityIdentifier("link")
    }

    /// The host is the part people recognise, so it carries the weight.
    private func address(_ link: String) -> some View {
        AddressText(link: link)
    }
}

struct AddressText: View {
    @Environment(\.dynamicTypeSize) private var size
    let link: String
    var points: CGFloat = 15

    var body: some View {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        func font(_ voice: Look.Voice) -> Font {
            Font(UIFontMetrics.default.scaledFont(for: Look.font(voice, points), compatibleWith: traits))
        }
        let host = LinkInput.host(link)
        return Text("https://").font(font(.mono)) + Text(host).font(font(.monoBold))
            + Text(link.dropFirst(8 + host.count)).font(font(.mono))
    }
}

/// Write or Read. The choice stays until it is changed.
private struct ModeSwitch: View {
    @EnvironmentObject private var bench: Workbench
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            half("mode_write", "pencil", read: false)
            half("mode_read", "eye", read: true)
        }
        .padding(4)
        .background(Capsule().fill(Color.track))
        .animation(.easeOut(duration: 0.18), value: bench.readOnly)
    }

    private func half(_ key: String, _ symbol: String, read: Bool) -> some View {
        let chosen = bench.readOnly == read
        return Button { bench.choose(readOnly: read) } label: {
            Label(words(key), systemImage: symbol)
                .voice(.bold, 16)
                .foregroundColor(chosen ? .forest : .soft)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if chosen {
                        Capsule().fill(Color.paper).shadow(color: .ink.opacity(0.12), radius: 0, y: 2)
                            .matchedGeometryEffect(id: "chosen", in: space)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(key)
    }
}

/// What was read from the card, in full, for whoever asks.
private struct Facts: View {
    let outcome: Presentation.Outcome

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(facts, id: \.0) { name, value in
                VStack(alignment: .leading, spacing: 1) {
                    Text(words(name)).voice(.body, 13).foregroundColor(.soft)
                    Text(value).voice(.mono, 14).foregroundColor(.ink).textSelection(.enabled)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.paper))
    }

    private var facts: [(String, String)] {
        var all: [(String, String)] = []
        if let card = outcome.card {
            all.append(("fact_chip", words("fact_bytes", card.profile.name, card.profile.capacity)))
            all.append(("fact_id", card.uidHex))
        }
        let touched = outcome.stage != .untouched
        if let content = outcome.content {
            let was: String
            switch content {
            case .link(let link): was = link
            case .blank: was = words("content_blank")
            case .ourInterruptedWrite: was = words("content_ours")
            case .unfamiliar: was = words("content_unknown")
            }
            all.append((touched ? "fact_before" : "fact_holds", was))
        }
        if touched {
            all.append(("fact_now", outcome.verdict.isVerifiedWrite ? outcome.request.destination
                        : words("content_unconfirmed")))
        }
        if !outcome.effort.isEmpty { all.append(("fact_contact", outcome.effort)) }
        if !outcome.verdict.isVerifiedWrite && outcome.verdict != .inspected && outcome.verdict != .alreadyDone {
            all.append(("fact_note", outcome.detail))
        }
        return all
    }
}

/// Whether there is anything to paste. This asks iOS yes or no; it never reads
/// what was copied, and iOS shows no notice for it.
final class Clipboard: ObservableObject {
    @Published private(set) var hasText = false
    private var watching: Set<AnyCancellable> = []

    init() {
        look()
        for name in [UIPasteboard.changedNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.publisher(for: name).receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.look() }.store(in: &watching)
        }
    }

    private func look() { hasText = UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs }
}

/// The system's own paste button: iOS hands over the clipboard only when it is
/// pressed, so nfcraft never looks at what was copied and never has to ask.
struct PasteLink: UIViewRepresentable {
    var filled = false
    let received: (String) -> Void

    final class Target: UIView {
        var received: (String) -> Void = { _ in }

        override func paste(itemProviders: [NSItemProvider]) {
            guard let item = itemProviders.first(where: { $0.canLoadObject(ofClass: String.self) || $0.canLoadObject(ofClass: URL.self) }) else {
                received("")
                return
            }
            let hand: (String?) -> Void = { text in
                DispatchQueue.main.async { [weak self] in self?.received(text ?? "") }
            }
            if item.canLoadObject(ofClass: String.self) {
                _ = item.loadObject(ofClass: String.self) { text, _ in hand(text) }
            } else {
                _ = item.loadObject(ofClass: URL.self) { url, _ in hand(url?.absoluteString) }
            }
        }
    }

    func makeUIView(context: Context) -> Target {
        let target = Target()
        target.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.url", "public.plain-text"])
        let look = UIPasteControl.Configuration()
        look.displayMode = .iconAndLabel
        look.cornerStyle = .capsule
        look.baseForegroundColor = filled ? Look.cream : Look.forest
        look.baseBackgroundColor = filled ? Look.forest : Look.track
        let button = UIPasteControl(configuration: look)
        button.target = target
        button.accessibilityIdentifier = "system-paste"
        button.translatesAutoresizingMaskIntoConstraints = false
        target.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: target.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: target.trailingAnchor),
            button.topAnchor.constraint(equalTo: target.topAnchor),
            button.bottomAnchor.constraint(equalTo: target.bottomAnchor),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: filled ? 56 : 44),
        ])
        target.setContentHuggingPriority(.required, for: .horizontal)
        target.setContentHuggingPriority(.required, for: .vertical)
        target.setContentCompressionResistancePriority(.required, for: .horizontal)
        return target
    }

    func updateUIView(_ target: Target, context: Context) {
        target.received = received
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Target, context: Context) -> CGSize? {
        let fit = uiView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        return CGSize(width: filled ? proposal.width ?? fit.width : fit.width, height: max(fit.height, filled ? 56 : 44))
    }
}
