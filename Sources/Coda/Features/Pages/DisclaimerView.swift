import SwiftUI

/// Full disclaimer text. Bump `version` whenever the terms change in substance:
/// every user is asked to accept again on next launch.
enum Disclaimer {
    // 6: Golia 用户须知弹窗（By：酸甜贤），老用户更新后也会看到一次。
    static let version = 6
    static let acceptedVersionKey = "disclaimer.acceptedVersion"

    struct Clause: Identifiable {
        let id: Int
        let title: String
        let body: String
    }

    static let summary = "使用 Golia 前请阅读以下条款，点按“我已知晓并同意”即表示接受。"

    static let clauses: [Clause] = [
        Clause(id: 1, title: "软件性质",
               body: "Golia 是开源的第三方音乐播放器（基于 Coda），本身不提供任何音乐内容。"),
        Clause(id: 2, title: "插件与音源",
               body: "插件和音源脚本来自第三方，会联网并可能使用你的账号信息，请只使用你信任的来源。由此导致的账号受限等风险由你承担。"),
        Clause(id: 3, title: "版权与用途",
               body: "内容版权归原权利人所有，仅供个人学习交流，请勿传播或商用，请支持正版。"),
        Clause(id: 4, title: "隐私",
               body: "开发者不收集任何数据。登录信息保存在本机；开启账号同步后，也会存入你的 iCloud Drive。"),
        Clause(id: 5, title: "免责",
               body: "本软件按“现状”提供，在法律允许范围内，开发者不对使用造成的损失负责。本项目以 AGPL v3.0 发布。"),
        Clause(id: 6, title: "其他",
               body: "如有侵权请通过 GitHub Issues 联系。条款更新后需重新确认。"),
    ]
}

/// Disclaimer page. With `onAgree`/`onDecline` it is the first-launch gate;
/// without them it is a read-only page with a close button.
struct DisclaimerView: View {
    var onAgree: (() -> Void)? = nil
    var onDecline: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var showsDeclineNotice = false

    private var isGate: Bool { onAgree != nil }

    var body: some View {
        Group {
            if isGate {
                gateCard
            } else {
                readOnlyPage
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
        .interactiveDismissDisabled(isGate)
        .alert("需要同意用户须知", isPresented: $showsDeclineNotice) {
            Button("返回阅读", role: .cancel) {}
        } message: {
            Text("同意后才能使用 Golia。如不同意，请关闭并删除本应用。")
        }
    }

    /// First-install notice card.
    private var gateCard: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text("By：酸甜贤")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("用户须知")
                        .font(.system(size: 28, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("为保障您的正常使用，请在使用本应用前仔细阅读相关说明。")
                    Text("使用本应用即表示您已了解应用的功能、使用规则及隐私保护政策。")
                    Text("我们将持续优化服务，为您提供更好的使用体验。")
                }
                .font(.system(size: 17))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    onAgree?()
                } label: {
                    Text("我已知晓并同意")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color(red: 0.05, green: 0.45, blue: 1.0),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button("不同意并退出") {
                    if let onDecline { onDecline() } else { showsDeclineNotice = true }
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readOnlyPage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "exclamationmark.shield")
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .accessibilityHidden(true)
                        Text("免责声明")
                            .font(.system(size: 28, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(Disclaimer.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Disclaimer.clauses) { clause in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(clause.id). \(clause.title)")
                                .font(.headline)
                            Text(clause.body)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            footer
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let onAgree {
            VStack(spacing: 10) {
                Button(action: onAgree) {
                    Text("同意并继续")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                Button("不同意") {
                    if let onDecline { onDecline() } else { showsDeclineNotice = true }
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        } else {
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.bordered)
        }
    }
}
