import SwiftUI
import NfcraftKit

/// The frame every page shares: a title, a way out, and the same paper.
private struct Paper<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var closes = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(words(title)).voice(.bold, 26).foregroundColor(.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                if closes {
                    Button(words("done")) { dismiss() }.buttonStyle(QuietButton())
                        .accessibilityIdentifier("close")
                }
            }
            .padding(.leading, 22).padding(.trailing, 10).padding(.top, 18).padding(.bottom, 4)
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.cream.ignoresSafeArea())
    }
}

/// A half-typed link is never a live target; its face grows as it is typed.
struct LinkEditor: View {
    @EnvironmentObject private var bench: Workbench
    @Environment(\.dismiss) private var dismiss
    @State var draft: String
    @State private var insisting = false
    @FocusState private var typing: Bool
    @StateObject private var clipboard = Clipboard()

    private var tidy: String { LinkInput.tidy(draft) }
    private var problem: Ndef.LinkProblem? { Ndef.problem(tidy) }

    var body: some View {
        Paper(title: "link_edit_action", closes: false) {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        TextField("https://example.com", text: $draft, axis: .vertical)
                            .voice(.mono, 17).foregroundColor(.ink)
                            .keyboardType(.URL).textContentType(.URL)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($typing)
                            .accessibilityLabel(words("url_accessibility"))
                            .accessibilityIdentifier("url")
                            .onChange(of: draft) { next in
                                // Return in a field that wraps means Done, not a second line.
                                if next.last == "\n" {
                                    draft = String(next.dropLast())
                                    finish()
                                }
                            }
                        FacePicture(link: problem == nil ? tidy : "", width: 54)
                            .opacity(problem == nil ? 1 : 0.25)
                            .animation(.easeOut(duration: 0.15), value: problem == nil)
                    }
                    .padding(.leading, 42).padding(.trailing, 14).padding(.vertical, 16)
                    .frame(minHeight: 92)
                    .background { TagPaper() }
                    if let verdict {
                        Text(words(verdict)).voice(.body, 15)
                            .foregroundColor(problem == nil ? .forest : .problem)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("verdict")
                    }
                    Button(words("done"), action: finish).buttonStyle(PrimaryButton())
                        .accessibilityIdentifier("save")
                    HStack {
                        if clipboard.hasText {
                            PasteLink { text in
                                draft = LinkInput.tidy(text.trimmingCharacters(in: .whitespacesAndNewlines))
                            }
                        }
                        Spacer()
                        Button(words("cancel")) { dismiss() }.buttonStyle(QuietButton())
                    }
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { typing = true }
    }

    /// Says what is right or wrong. Empty is only wrong on Done.
    private var verdict: String? {
        let raw = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !insisting && "https://".hasPrefix(raw) { return nil }
        guard let problem else { return Ndef.fits(tidy, .ntag213) ? "link_good" : "link_good_large" }
        switch problem {
        case .empty: return "problem_empty"
        case .notASCII: return "problem_ascii"
        case .tooLong: return "problem_long"
        case .backslash: return "problem_backslash"
        case .notHTTPS: return "problem_https"
        case .fragment: return "problem_fragment"
        case .login: return "problem_login"
        case .port: return "problem_port"
        case .host: return "problem_host"
        }
    }

    private func finish() {
        guard problem == nil else {
            insisting = true
            if let verdict { UIAccessibility.post(notification: .announcement, argument: words(verdict)) }
            return
        }
        let link = tidy
        dismiss()
        if link != bench.link { bench.set(link: link) }
    }
}

/// A link with its face. Long links wrap; the end is often what differs.
private struct LinkRow: View {
    let link: String

    var body: some View {
        HStack(spacing: 14) {
            FacePicture(link: link, width: 44)
            AddressText(link: link).foregroundColor(.ink).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 56)
    }
}

struct RecentPage: View {
    @EnvironmentObject private var bench: Workbench
    @Environment(\.dismiss) private var dismiss
    @State private var clearing = false

    var body: some View {
        Paper(title: "recent_title") {
            ScrollView {
                VStack(spacing: 10) {
                    if bench.recent.entries.isEmpty { Note(key: "recent_empty") }
                    ForEach(bench.recent.entries, id: \.self) { link in
                        Button {
                            dismiss()
                            bench.set(link: link)
                        } label: {
                            LinkRow(link: link).padding(.horizontal, 16).padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.paper))
                        }
                        .buttonStyle(.plain)
                    }
                    if !bench.recent.entries.isEmpty {
                        Button(words("clear_history")) { clearing = true }.buttonStyle(QuietButton())
                    }
                }
                .padding(20)
            }
        }
        .alert(words("clear_history_title"), isPresented: $clearing) {
            Button(words("cancel"), role: .cancel) {}
            Button(words("clear_history"), role: .destructive) { if !bench.clearRecent() { dismiss() } }
        } message: {
            Text(words("clear_history_message"))
        }
    }
}

struct GuidePage: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Paper(title: "help_title") {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    step(.readyWrite, at: 60, 1)
                    step(.checking, at: 0.4, 2)
                    step(.written, at: 60, 3)
                    Note(key: "guide_faq")
                    Button(words("email_support")) {
                        if let url = URL(string: "mailto:\(words("support_email"))?subject=nfcraft%20feedback") { openURL(url) }
                    }
                    .buttonStyle(QuietButton())
                }
                .padding(20)
            }
        }
    }

    private func step(_ scene: NfcraftKit.Scene, at time: TimeInterval, _ number: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            StageView(scene: scene, face: LinkFace(link: "https://example.com/"), slip: "example.com", frozen: time)
                .frame(height: 138).frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color(scene.ground.color))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.bottom, 6)
            Text(words("guide_\(number)_title")).voice(.bold, 19).foregroundColor(.ink)
            Text(words("guide_\(number)_body")).voice(.body, 16).foregroundColor(.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Longer copy, with **bold** where the text asks for it.
private struct Note: View {
    let key: String

    var body: some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let text = (try? AttributedString(markdown: words(key), options: options)) ?? AttributedString(words(key))
        return Text(text).voice(.body, 16).lineSpacing(3).foregroundColor(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PrivacyPage: View {
    var body: some View {
        Paper(title: "privacy_title") {
            ScrollView { Note(key: "privacy_body").padding(.horizontal, 22).padding(.vertical, 14) }
        }
    }
}

struct LabelsPage: View {
    @EnvironmentObject private var bench: Workbench
    @Environment(\.dismiss) private var dismiss
    @State private var left: Set<String> = []

    private var chosen: [String] { bench.recent.entries.filter { !left.contains($0) } }

    var body: some View {
        Paper(title: "labels_title") {
            ScrollView {
                VStack(spacing: 10) {
                    if bench.recent.entries.isEmpty { Note(key: "recent_empty") }
                    ForEach(bench.recent.entries, id: \.self) { link in
                        let on = !left.contains(link)
                        Button {
                            if on { left.insert(link) } else { left.remove(link) }
                        } label: {
                            HStack {
                                LinkRow(link: link)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 22)).foregroundColor(on ? .forest : .soft)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.paper))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(link)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(20)
            }
            if !bench.recent.entries.isEmpty {
                Button(words("labels_next")) {
                    LabelPrinter.print(chosen) { problem in
                        // The list stays for another try, unless there is no printing at all.
                        if let problem {
                            dismiss()
                            bench.toast = words(problem)
                        }
                    }
                }
                .buttonStyle(PrimaryButton())
                .disabled(chosen.isEmpty)
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
        }
    }
}

/// Recent links as plain text, to or from another phone of either kind.
struct TransferPage: View {
    @EnvironmentObject private var bench: Workbench
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var problem: String?
    @State private var merged: [String]?

    var body: some View {
        Paper(title: "transfer_links") {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Note(key: "transfer_body")
                    if !bench.recent.entries.isEmpty {
                        Text(LinkTransfer.export(bench.recent.entries)).voice(.mono, 14).foregroundColor(.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16).background(RoundedRectangle(cornerRadius: 14).fill(Color.paper))
                        ShareLink(item: LinkTransfer.export(bench.recent.entries)) {
                            Label(words("export_links"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(QuietButton())
                    }
                    Text(words("import_links")).voice(.bold, 19).foregroundColor(.ink).padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    Note(key: "import_body")
                    TextField(words("import_hint"), text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .voice(.mono, 15).foregroundColor(.ink)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(16).background(RoundedRectangle(cornerRadius: 14).fill(Color.paper))
                        .accessibilityIdentifier("import")
                    if let problem { Text(problem).voice(.body, 15).foregroundColor(.problem) }
                    Button(words("preview_links"), action: preview).buttonStyle(PrimaryButton())
                }
                .padding(20)
            }
        }
        .alert(words("preview_links"), isPresented: Binding { merged != nil } set: { if !$0 { merged = nil } },
               presenting: merged) { links in
            Button(words("cancel"), role: .cancel) {}
            Button(words("import_links")) {
                dismiss()
                bench.importLinks(links)
            }
        } message: { links in
            Text(words("import_preview", links.count, LinkTransfer.export(links)))
        }
    }

    private func preview() {
        problem = nil
        do {
            merged = try LinkTransfer.merge(bench.recent.entries, text)
        } catch LinkTransfer.Refused.tooMuch {
            problem = words("import_too_many")
        } catch LinkTransfer.Refused.control {
            problem = words("import_control")
        } catch LinkTransfer.Refused.badLine(let line) {
            problem = words("import_bad_line", line)
        } catch LinkTransfer.Refused.nothing {
            problem = words("import_nothing")
        } catch {
            problem = words("import_full")
        }
        if let problem { UIAccessibility.post(notification: .announcement, argument: problem) }
    }
}
