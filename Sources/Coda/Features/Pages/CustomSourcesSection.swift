import SwiftUI
import UniformTypeIdentifiers

/// Pickers and alerts for the custom-source section, hosted on the settings
/// Form (iOS dismisses presentations hosted on a Section when the List re-renders).
@MainActor
final class CustomSourcesPresentation: ObservableObject {
    @Published var showsLinkPrompt = false
    @Published var link = ""
    @Published var isImporting = false
    @Published var importError: String? {
        didSet { if let importError { RunLog.error(.source, "音源导入失败：\(importError)") } }
    }
    @Published var pendingDeletion: CustomSource?
    @Published var pendingRename: CustomSource?
    @Published var renameText = ""

    /// Every file stays pickable (`.item`): scripts arrive with any extension
    /// or type the providing app gave them, and the store checks the content.
    static let scriptContentTypes: [UTType] = [.item, .data, .javaScript, .plainText]

    func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls) where urls.count == 1:
            importFile(urls[0])
        case .success(let urls):
            importFiles(urls)
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError { importError = error.localizedDescription }
        }
    }

    private func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard !isImporting else {
            ToastCenter.shared.show(String(localized: "正在导入音源，请稍候"))
            return
        }
        let files: [(data: Data?, url: URL)] = urls.map { url in
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: url), url)
        }
        isImporting = true
        Task { @MainActor in
            defer { isImporting = false }
            var imported = 0
            var failures: [String] = []
            for file in files {
                do {
                    guard let data = file.data else { throw CocoaError(.fileReadUnknown) }
                    _ = try await CustomSourceStore.shared.importScript(data, fileName: file.url.lastPathComponent)
                    imported += 1
                } catch {
                    failures.append("\(file.url.lastPathComponent)：\(error.localizedDescription)")
                }
            }
            if failures.isEmpty {
                ToastCenter.shared.show(String(localized: "已导入 \(imported) 个音源"))
            } else {
                importError = String(localized: "已导入 \(imported) 个音源，\(failures.count) 个失败：") + "\n" + failures.joined(separator: "\n")
            }
        }
    }

    func importFile(_ url: URL) {
        guard !isImporting else {
            ToastCenter.shared.show(String(localized: "正在导入音源，请稍候"))
            return
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            run { try await CustomSourceStore.shared.importScript(data, fileName: url.lastPathComponent) }
        } catch {
            importError = error.localizedDescription
        }
    }

    func importLink(_ address: String) {
        run { try await CustomSourceStore.shared.importOnline(address) }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> CustomSource) {
        guard !isImporting else {
            ToastCenter.shared.show(String(localized: "正在导入音源，请稍候"))
            return
        }
        isImporting = true
        Task { @MainActor in
            defer { isImporting = false }
            do {
                let source = try await operation()
                if case .failed(let message) = CustomSourceStore.shared.statuses[source.id] {
                    importError = String(localized: "已导入「\(source.name)」，但加载失败：\(message)")
                } else {
                    ToastCenter.shared.show(String(localized: "已导入「\(source.name)」"))
                }
            } catch {
                importError = error.localizedDescription
            }
        }
    }
}

/// Settings → 自定义源管理: scripts the user imports in the LX Music custom-source
/// format. Coda ships none. Enabled scripts are listed first, disabled ones
/// after them; the order is kept automatically and cannot be changed by hand.
struct CustomSourcesSection: View {
    @AppStorage(HostFeature.customLatency.key) private var showLatency = true
    @AppStorage(HostFeature.sourceRename.key) private var allowRename = true
    @ObservedObject private var store = CustomSourceStore.shared
    @ObservedObject var presentation: CustomSourcesPresentation
    @EnvironmentObject private var fileImporter: FilePicker
    @Environment(\.openURL) private var openURL
    #if os(macOS)
    @State private var dragging: String?
    @State private var dragStart: (index: Int, height: CGFloat)?
    @State private var rowFrames: [String: CGRect] = [:]
    #endif

    var body: some View {
        Section {
            ForEach(store.sources) { source in
                row(source)
            }
            .onDelete { offsets in
                offsets.map { store.sources[$0] }.forEach { store.remove($0.id) }
            }

            if showLatency && store.hasEnabledSources {
                Button { store.measureLatenciesAndSort() } label: {
                    actionLabel(
                        store.isMeasuringLatency ? "正在测速并按延迟排序…" : "检测延迟并按速度优先排序",
                        systemImage: "speedometer"
                    )
                }
                .modifier(AccountActionStyle())
                .disabled(store.isMeasuringLatency)

                if store.hasSortableLatencies && !store.isMeasuringLatency {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            _ = store.sortByLatency(notify: true)
                        }
                    } label: {
                        actionLabel("按延迟重新排序（最快置顶）", systemImage: "arrow.up.arrow.down")
                    }
                    .modifier(AccountActionStyle())
                }
            }
            Button {
                fileImporter.present(CustomSourcesPresentation.scriptContentTypes, asCopy: true,
                                     allowsMultipleSelection: true) { [presentation] in
                    presentation.importFiles($0)
                }
            } label: {
                actionLabel("本地导入", systemImage: "doc.badge.plus")
            }
            .modifier(AccountActionStyle())
            Button {
                presentation.link = ""
                presentation.showsLinkPrompt = true
            } label: {
                actionLabel("在线导入", systemImage: "link.badge.plus")
            }
            .modifier(AccountActionStyle())
            NavigationLink {
                CustomSourceCatalogView()
            } label: {
                actionLabel("音源合集", systemImage: "tray.full")
            }
            .modifier(AccountActionStyle())
            if presentation.isImporting { ProgressView("正在导入音源…") }
        } header: {
            SettingsPageHeader("自定义源管理")
        }
        .disabled(presentation.isImporting)
        .task { await store.loadEnabled() }
    }

    private func actionLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func row(_ source: CustomSource) -> some View {
        HStack(spacing: Theme.Spacing.control) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: Binding(get: { source.isEnabled }, set: { enabled in
                    withAnimation { store.setEnabled(source.id, enabled) }
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            availabilityDot(source)
                            Text(source.name)
                            if showLatency { latency(source) }
                        }
                        if let detail = Self.detail(source) {
                            Text(detail)
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        status(source)
                    }
                }
                if let notice = store.updateNotices[source.id] {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.log)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.orange)
                            .lineLimit(3)
                        if let url = notice.url {
                            Button("查看更新") { openURL(url) }
                                .font(Theme.Typography.caption)
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .contextMenu {
            if allowRename {
                Button {
                    presentation.renameText = source.name
                    presentation.pendingRename = source
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
            }
            Button {
                Task { await store.reload(source.id) }
            } label: {
                Label("重新加载", systemImage: "arrow.clockwise")
            }
            if showLatency && source.isEnabled {
                Button {
                    store.measureLatency(source.id)
                } label: {
                    Label("检测延迟", systemImage: "speedometer")
                }
            }
            if let address = source.sourceURL {
                Button {
                    presentation.importLink(address)
                } label: {
                    Label("重新下载", systemImage: "arrow.down.circle")
                }
            }
            Divider()
            Button(role: .destructive) {
                presentation.pendingDeletion = source
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        #if os(iOS)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                presentation.pendingDeletion = source
            } label: {
                Label("删除", systemImage: "trash")
            }
            if allowRename {
                Button {
                    presentation.renameText = source.name
                    presentation.pendingRename = source
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
                .tint(.blue)
            }
        }
        #endif
    }

    #if os(macOS)
    /// The ≡ grip, like the play queue's: drag it up or down and the row
    /// trades places with each row the pointer passes.
    private func dragHandle(_ source: CustomSource) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(dragging == source.id ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
            .frame(width: 28, height: 36)
            .contentShape(Rectangle())
            #if os(macOS)
            .onHover { inside in
                if inside { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
            #endif
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { value in reorder(source.id, by: value.translation.height) }
                    .onEnded { _ in
                        dragging = nil
                        dragStart = nil
                    }
            )
            .accessibilityLabel("拖动以调整「\(source.name)」的顺序")
    }

    /// Moves the row one place per row height dragged, counted from where
    /// the drag began, so it does not depend on other rows' frames updating.
    private func reorder(_ id: String, by translation: CGFloat) {
        guard let current = store.sources.firstIndex(where: { $0.id == id }) else { return }
        if dragging != id || dragStart == nil {
            dragging = id
            dragStart = (current, max(rowFrames[id]?.height ?? 60, 30))
        }
        guard let start = dragStart else { return }
        let target = min(max(start.index + Int((translation / start.height).rounded()), 0), store.sources.count - 1)
        guard target != current else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            store.move(fromOffsets: [current], toOffset: target > current ? target + 1 : target)
        }
    }
    #endif

    /// Green when the script loaded and declared platforms, red when it failed,
    /// gray (breathing while loading) when it is off or not loaded yet.
    private func availabilityDot(_ source: CustomSource) -> some View {
        let status = store.statuses[source.id] ?? .idle
        let (color, label): (Color, String) = {
            guard source.isEnabled else { return (.gray, String(localized: "已停用")) }
            switch status {
            case .ready: return (.green, String(localized: "可用"))
            case .failed: return (.red, String(localized: "不可用"))
            case .loading: return (.gray, String(localized: "加载中…"))
            case .idle: return (.gray, String(localized: "未加载"))
            }
        }()
        return StatusDot(color: color, isChecking: source.isEnabled && status == .loading, help: label,
                         accessibilityLabel: String(localized: "音源状态：\(label)"))
    }

    /// "320 ms" beside the name, colored by how long a song would take to start.
    @ViewBuilder
    private func latency(_ source: CustomSource) -> some View {
        let isFastest = source.isEnabled && store.fastestEnabledSourceID == source.id
        switch store.latencies[source.id] {
        case .measuring:
            ProgressView()
                .controlSize(.mini)
                .accessibilityLabel("正在检测延迟…")
        case .measured(let milliseconds):
            HStack(spacing: 4) {
                Text(verbatim: "\(milliseconds) ms")
                    .font(Theme.Typography.caption.monospacedDigit())
                    .foregroundStyle(Self.latencyColor(milliseconds))
                    .fixedSize()
                if isFastest {
                    Text("最快")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.green.opacity(0.15), in: Capsule())
                }
            }
            .help("从请求播放地址到收到音频数据的时间")
            .accessibilityLabel("延迟 \(milliseconds) 毫秒")
        case .failed:
            Text("检测失败")
                .font(Theme.Typography.caption)
                .foregroundStyle(.red)
                .fixedSize()
        case nil:
            if source.isEnabled, let savedMs = source.lastLatencyMs {
                HStack(spacing: 4) {
                    Text(verbatim: "\(savedMs) ms")
                        .font(Theme.Typography.caption.monospacedDigit())
                        .foregroundStyle(Self.latencyColor(savedMs).opacity(0.85))
                        .fixedSize()
                    if isFastest {
                        Text("最快")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.green.opacity(0.15), in: Capsule())
                    }
                }
                .help("上次检测的延迟时间")
                .accessibilityLabel("上次延迟 \(savedMs) 毫秒")
            }
        }
    }

    static func latencyColor(_ milliseconds: Int) -> Color {
        switch milliseconds {
        case ..<500: return .green
        case ..<1500: return .orange
        default: return .red
        }
    }

    /// Why the latency check failed; shown only when the script itself loaded.
    private func latencyFailure(_ source: CustomSource) -> String? {
        if case .failed(let message) = store.latencies[source.id] { return message }
        return nil
    }

    @ViewBuilder
    private func status(_ source: CustomSource) -> some View {
        switch store.statuses[source.id] ?? .idle {
        case .loading:
            Text("正在加载…")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(message)
                .font(Theme.Typography.caption)
                .foregroundStyle(.red)
                .lineLimit(3)
        case .idle, .ready:
            if let summary = Self.capabilitySummary(source.capabilities) {
                Text(summary)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            if let message = latencyFailure(source) {
                Text(message)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.red)
                    .lineLimit(3)
            }
        }
    }

    /// "v1.2 · 作者"; versions already spelled with a leading v keep it once.
    static func detail(_ source: CustomSource) -> String? {
        let version = source.version.trimmingCharacters(in: .whitespaces)
        let versionText = version.isEmpty ? nil
            : (version.first.map { $0 == "v" || $0 == "V" } == true ? version : "v\(version)")
        let parts = [versionText, source.author.isEmpty ? nil : source.author].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static let platformNames = ["wy": "网易云", "tx": "QQ 音乐", "kg": "酷狗", "kw": "酷我", "mg": "咪咕", "qs": "汽水"]

    /// "网易云、QQ 音乐 · 最高 无损": the best tier by the name the source list uses.
    static func capabilitySummary(_ capabilities: [String: [String]]?) -> String? {
        guard let capabilities, !capabilities.isEmpty else { return nil }
        let names = CustomAudioSource.searchablePlatforms.filter { capabilities[$0] != nil }.compactMap { platformNames[$0] }
        let listed = capabilities.values.map(LXQualityToken.effective)
        let best = CustomAudioSource.tokenOrder.last { token in listed.contains { $0.contains(token) } }
        return names.joined(separator: "、") + (best.map { " · 最高 \(CustomSourcePin.tokenTitle($0))" } ?? "")
    }
}

struct CustomSourcesPresenter: ViewModifier {
    @ObservedObject var presentation: CustomSourcesPresentation

    func body(content: Content) -> some View {
        content
            .alert("在线导入", isPresented: $presentation.showsLinkPrompt) {
                TextField("https://", text: $presentation.link)
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                Button("导入") { presentation.importLink(presentation.link) }
                Button("取消", role: .cancel) {}
            }
            .alert("导入失败", isPresented: Binding(get: { presentation.importError != nil },
                                                set: { if !$0 { presentation.importError = nil } })) {
                Button("好", role: .cancel) { presentation.importError = nil }
            } message: {
                Text(presentation.importError ?? "")
            }
            .alert("删除音源？", isPresented: Binding(get: { presentation.pendingDeletion != nil },
                                                 set: { if !$0 { presentation.pendingDeletion = nil } }),
                   presenting: presentation.pendingDeletion) { source in
                Button("删除", role: .destructive) { CustomSourceStore.shared.remove(source.id) }
                Button("取消", role: .cancel) {}
            } message: { source in
                Text("将删除「\(source.name)」，之后需要重新导入才能使用。")
            }
            .alert("重命名音源", isPresented: Binding(get: { presentation.pendingRename != nil },
                                                  set: { if !$0 { presentation.pendingRename = nil } }),
                   presenting: presentation.pendingRename) { source in
                TextField("音源名称", text: $presentation.renameText)
                Button("保存") {
                    let trimmed = presentation.renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        CustomSourceStore.shared.rename(source.id, to: trimmed)
                        ToastCenter.shared.show(String(localized: "已重命名为「\(String(trimmed.prefix(48)))」"))
                    }
                    presentation.pendingRename = nil
                }
                .disabled(presentation.renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("取消", role: .cancel) { presentation.pendingRename = nil }
            } message: { source in
                Text("为「\(source.name)」输入新的显示名称")
            }
    }
}

/// Built-in 音源合集: the AnhePlayer source catalog
/// (https://anhe-player.loc.cc/sources/), fetched live with its 4-hourly
/// availability checks. Tapping 导入 downloads that script into 自定义源管理.
struct CustomSourceCatalogView: View {
    struct Entry: Decodable, Identifiable {
        struct Stats: Decodable { var ok: Int; var tested: Int; var total: Int }
        var id: String
        var name: String
        var category: String?
        var version: String?
        var author: String?
        var description: String?
        var status: String?
        var remote: Bool?
        var sourceUrl: String?
        var stats: Stats?

        var downloadURL: String {
            if remote == true, let sourceUrl { return sourceUrl }
            return "https://anhe-player.loc.cc/sources/\(id).js"
        }
        var statusText: String {
            switch status {
            case "available": return String(localized: "可用")
            case "partial": return String(localized: "部分可用")
            case "unavailable": return String(localized: "不可用")
            case "network_error": return String(localized: "检测网络异常")
            default: return String(localized: "未检测")
            }
        }
        var statusColor: Color {
            switch status {
            case "available": return .green
            case "partial": return .orange
            case "unavailable": return .red
            default: return .gray
            }
        }
    }

    private struct Document: Decodable {
        var generatedAt: String?
        var sources: [Entry]
    }

    @ObservedObject private var store = CustomSourceStore.shared
    @State private var entries: [Entry] = []
    @State private var generatedAt: String?
    @State private var error: String?
    @State private var importingID: String?

    var body: some View {
        Form {
            if entries.isEmpty, error == nil {
                Section { HStack { ProgressView(); Text("正在拉取音源合集…") } }
            }
            if let error {
                Section {
                    Text(error).foregroundStyle(.red)
                    Button("重试") { Task { await load() } }
                }
            }
            ForEach(grouped, id: \.category) { group in
                Section(group.category) {
                    ForEach(group.entries) { entry in row(entry) }
                }
            }
            if let generatedAt {
                Section {
                    Text("检测数据更新于 \(generatedAt)，每 4 小时自动检测一次。来源：anhe-player.loc.cc")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .pageFormStyle()
        .navigationTitle("音源合集")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .refreshable { await load() }
        .task { if entries.isEmpty { await load() } }
    }

    private var grouped: [(category: String, entries: [Entry])] {
        let order = ["优质", "标准", "一般", "在线"]
        let groups = Dictionary(grouping: entries) { $0.category ?? "其他" }
        return groups.keys
            .sorted { (order.firstIndex(of: $0) ?? order.count) < (order.firstIndex(of: $1) ?? order.count) }
            .map { (category: $0, entries: groups[$0] ?? []) }
    }

    private func row(_ entry: Entry) -> some View {
        HStack(spacing: Theme.Spacing.control) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(entry.statusColor).frame(width: 8, height: 8)
                    Text(entry.name).lineLimit(1)
                }
                Text(detail(entry))
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button(buttonTitle(entry)) { importEntry(entry) }
                .buttonStyle(.borderless)
                .disabled(importingID != nil)
            if importingID == entry.id { ProgressView().controlSize(.small) }
        }
    }

    private func detail(_ entry: Entry) -> String {
        var parts = [entry.statusText]
        if let stats = entry.stats { parts.append(String(localized: "可用平台 \(stats.ok)/\(stats.tested)")) }
        if let version = entry.version, !version.isEmpty { parts.append("v\(version)") }
        if let author = entry.author, !author.isEmpty { parts.append(author) }
        return parts.joined(separator: " · ")
    }

    private func buttonTitle(_ entry: Entry) -> String {
        let installed = store.sources.first { $0.name == String(entry.name.prefix(48)) }
        guard let installed else { return String(localized: "导入") }
        return installed.version == (entry.version ?? "") ? String(localized: "已导入") : String(localized: "更新")
    }

    private func importEntry(_ entry: Entry) {
        importingID = entry.id
        Task { @MainActor in
            defer { importingID = nil }
            do {
                let source = try await store.importOnline(entry.downloadURL)
                ToastCenter.shared.show(String(localized: "已导入「\(source.name)」"))
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func load() async {
        do {
            var request = URLRequest(url: URL(string: "https://anhe-player.loc.cc/sources-status.json")!,
                                     timeoutInterval: 20)
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw CustomSourceStore.ImportError.download(http.statusCode)
            }
            let document = try JSONDecoder().decode(Document.self, from: data)
            entries = document.sources
            generatedAt = document.generatedAt.map { String($0.prefix(16)).replacingOccurrences(of: "T", with: " ") }
            error = nil
        } catch {
            if entries.isEmpty { self.error = String(localized: "拉取音源合集失败：\(error.localizedDescription)") }
        }
    }
}
