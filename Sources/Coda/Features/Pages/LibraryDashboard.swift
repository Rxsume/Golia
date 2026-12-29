import SwiftUI

/// 音乐库面板：最近播放 / 听歌排行 / 睡眠定时 / 账号同步四个圆形入口，
/// 本周听歌报告卡，以及省电与温控 / AutoMix / 插件与音源 / 缓存管理四块磁贴。
/// 底层功能都接现有实现（最近播放页、播放排行、SleepTimer、iCloud 同步、
/// ListeningLog 报告、AutoMix、插件与自定义源、存储空间），省电与温控为新增。
struct LibraryDashboard: View {
    let onRecents: () -> Void
    let onRanking: () -> Void
    let onSync: () -> Void
    let onReport: () -> Void
    let onSettingsPage: (SettingsPage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.component) {
            shortcutRow
            reportCard
            tiles
        }
    }

    // MARK: - 四个圆形入口

    private var shortcutRow: some View {
        // Four equal columns so circles and labels line up regardless of
        // label width or the sleep-timer menu's own sizing.
        HStack(alignment: .top, spacing: 0) {
            shortcut(icon: "clock.fill", title: String(localized: "最近播放"), action: onRecents)
                .frame(maxWidth: .infinity)
            shortcut(icon: "chart.bar.fill", title: String(localized: "听歌排行"), action: onRanking)
                .frame(maxWidth: .infinity)
            SleepTimerShortcut()
                .frame(maxWidth: .infinity)
            shortcut(icon: "arrow.triangle.2.circlepath", title: String(localized: "账号同步"), action: onSync)
                .frame(maxWidth: .infinity)
        }
    }

    private func shortcut(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DashboardShortcutLabel(icon: icon, title: title, highlighted: false)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(title)
    }

    // MARK: - 听歌报告卡

    private var reportCard: some View {
        ListeningReportCard(action: onReport)
    }

    // MARK: - 四块磁贴

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.control),
                            GridItem(.flexible(), spacing: Theme.Spacing.control)],
                  spacing: Theme.Spacing.control) {
            PowerThermalTile { onSettingsPage(.powerDiagnostics) }
            AutoMixTile { onSettingsPage(.autoMix) }
            PluginsTile { onSettingsPage(.plugins) }
            DashboardTile(icon: "internaldrive.fill", iconColor: .primary,
                          title: String(localized: "缓存管理"),
                          subtitle: String(localized: "清理与备份")) {
                onSettingsPage(.storage)
            }
        }
    }
}

/// 圆形玻璃图标 + 下方标题，四个入口共用。
private struct DashboardShortcutLabel: View {
    let icon: String
    let title: String
    let highlighted: Bool

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .frame(width: 64, height: 64)
                .libraryGlass(in: Circle())
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(highlighted ? Theme.accent : .primary)
                .lineLimit(1)
                .frame(height: 20)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// 睡眠定时入口：点开选时长，生效中标题变红（与截图一致）。
private struct SleepTimerShortcut: View {
    @ObservedObject private var player = PlayerService.shared
    @ObservedObject private var sleepTimer: SleepTimer
    @State private var showsOptions = false

    init() {
        _sleepTimer = ObservedObject(wrappedValue: PlayerService.shared.sleepTimer)
    }

    var body: some View {
        // A plain Button, not a Menu: on iOS 26/27 the Menu style inflates
        // its label, making this circle larger than the other shortcuts.
        Button {
            showsOptions = true
        } label: {
            DashboardShortcutLabel(icon: "moon.zzz.fill",
                                   title: String(localized: "睡眠定时"),
                                   highlighted: sleepTimer.state.isActive)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("睡眠定时")
        .accessibilityValue(sleepTimer.state.isActive ? activeStatus : String(localized: "未开启"))
        .confirmationDialog(sleepTimer.state.isActive ? activeStatus : String(localized: "睡眠定时"),
                            isPresented: $showsOptions, titleVisibility: .visible) {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button(String(localized: "\(minutes) 分钟")) {
                    sleepTimer.schedule(afterMinutes: minutes)
                }
                .disabled(!player.hasCurrentTrack)
            }
            Button("当前歌曲结束时停止") {
                sleepTimer.scheduleAtEndOfCurrentTrack()
            }
            .disabled(!player.hasCurrentTrack)
            if sleepTimer.state.isActive {
                Button("取消睡眠定时", role: .destructive) {
                    sleepTimer.cancel()
                }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var activeStatus: String {
        switch sleepTimer.state {
        case .inactive:
            return String(localized: "未开启")
        case .countdown(let deadline):
            return String.localizedStringWithFormat(
                String(localized: "剩余 %@"),
                Formatters.duration(max(0, deadline.timeIntervalSinceNow)))
        case .endOfCurrentTrack:
            return String(localized: "将在当前歌曲结束时停止")
        }
    }
}

/// 本周听歌报告卡：总时长 + Top 3 单曲，点开完整报告。
private struct ListeningReportCard: View {
    let action: () -> Void
    @ObservedObject private var log = ListeningLog.shared
    @State private var report: ListeningReport?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                HStack(spacing: Theme.Spacing.small) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.accent)
                    Text("听歌报告")
                        .font(.system(size: 20, weight: .bold))
                    Text("本周")
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .bottom, spacing: Theme.Spacing.component) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                        Text(durationTitle)
                            .font(.system(size: 40, weight: .bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("本周听歌（本机记录）")
                            .font(Theme.Typography.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    weekBars
                }

                if let report, !report.songs.isEmpty {
                    Divider()
                    HStack {
                        Text("Top 3 本周单曲")
                            .font(Theme.Typography.secondary.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        HStack(spacing: 4) {
                            Image(systemName: "headphones")
                            Text("耳机图")
                        }
                        .font(Theme.Typography.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.quaternary, in: Capsule())
                    }
                    ForEach(Array(report.songs.prefix(3))) { song in
                        HStack(spacing: Theme.Spacing.control) {
                            CachedAsyncImage(url: song.track.album.picUrl.flatMap(URL.init(string:))) {
                                Rectangle().fill(.quaternary)
                            }
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text(song.track.name)
                                .font(Theme.Typography.trackTitle)
                                .lineLimit(1)
                            Text("— \(song.track.artistNames)")
                                .font(Theme.Typography.secondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                } else {
                    Text(log.isLoaded ? String(localized: "本周还没有听歌记录，播放歌曲后这里会生成报告")
                                      : String(localized: "正在读取听歌记录…"))
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(Theme.Spacing.component)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("听歌报告，本周 \(durationTitle)")
        .task {
            await log.load()
            refresh()
        }
        .onChange(of: log.events.count) { _ in refresh() }
        .onChange(of: log.isLoaded) { _ in refresh() }
    }

    private var durationTitle: String {
        ListeningReport.durationText(report?.totalSeconds ?? 0)
    }

    /// 本周每天听歌时长的迷你柱状图。
    private var weekBars: some View {
        let buckets = report?.buckets ?? []
        let peak = max(buckets.map(\.seconds).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(buckets) { bucket in
                Capsule()
                    .fill(bucket.seconds > 0
                          ? AnyShapeStyle(LinearGradient(colors: [.teal, .indigo],
                                                         startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(.quaternary))
                    .frame(width: 8, height: bucket.seconds > 0
                           ? max(14, 56 * bucket.seconds / peak) : 8)
            }
        }
        .frame(height: 56, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func refresh() {
        report = ListeningReport(events: log.events, tracks: log.tracks, period: .week, offset: 0)
    }
}

// MARK: - 磁贴

private struct DashboardTile: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.control) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subtitle)
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Spacing.component)
            .padding(.vertical, Theme.Spacing.component)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("\(title)，\(subtitle)")
    }
}

private struct PowerThermalTile: View {
    let action: () -> Void
    @EnvironmentObject private var settings: SettingsManager

    private static var thermalDescription: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return String(localized: "正常")
        case .fair: return String(localized: "微热")
        case .serious: return String(localized: "较热")
        case .critical: return String(localized: "过热")
        @unknown default: return String(localized: "正常")
        }
    }

    var body: some View {
        DashboardTile(icon: "bolt.fill", iconColor: .green,
                      title: String(localized: "省电与温控"),
                      subtitle: settings.lowPowerMode
                          ? String(localized: "轻量省电已开 · 温度\(Self.thermalDescription)")
                          : String(localized: "温度\(Self.thermalDescription)"),
                      action: action)
    }
}

private struct AutoMixTile: View {
    let action: () -> Void
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        DashboardTile(icon: "point.topleft.down.to.point.bottomright.curvepath",
                      iconColor: Theme.accent,
                      title: "AutoMix",
                      subtitle: settings.automixEnabled
                          ? String(localized: "智能混音中")
                          : String(localized: "智能混音已关闭"),
                      action: action)
    }
}

private struct PluginsTile: View {
    let action: () -> Void
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var sources = CustomSourceStore.shared

    var body: some View {
        let installed = plugins.plugins.count + sources.sources.count
        DashboardTile(icon: "checkmark.seal.fill", iconColor: .green,
                      title: String(localized: "插件与音源"),
                      subtitle: installed > 0
                          ? String(localized: "\(installed) 个已安装")
                          : String(localized: "暂未安装"),
                      action: action)
    }
}
