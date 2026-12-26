<p align="center">
  <img src="docs/assets/icon.png" width="128" alt="Golia 图标">
</p>

<h1 align="center">Golia</h1>

<h3 align="center">流光歌词 · 好的音乐，没有“围墙”</h3>

<p align="center">面向 Mac、iPhone 与 iPad 的原生 SwiftUI 音乐客户端。</p>

<p align="center">
  macOS 15+ · iOS / iPadOS 16+ · 开源免费
</p>

---

Golia 由两部分合并而成：

- **底座**：[Coda 0.1.7](https://github.com/Wow-CaiCai/Coda/releases/tag/v0.1.7)（Wow-CaiCai/Coda），原生 SwiftUI 音乐客户端——多平台在线音乐、本地与 Navidrome、逐字同步歌词、封面取色播放页、Cover Flow、动态封面等功能均来自 Coda。
- **流光页面**：Golia 原 Folia 网页版的 classic 可视化（单行居中歌词、逐字点亮、发光、呼吸浮动），已用 SwiftUI 原生重写在 `Sources/Coda/Features/Player/FlowingLightLyricsView.swift`，是播放页默认歌词页；歌词区右下角的「流光歌词」按钮可切回 Coda 的滚动歌词。

原 Golia 的 React/Electron 网页版文件已全部移除，只保留流光页面（原生重写）。旧版代码在合并前的 `main` 历史与 `v0.7.29-lx26` 等标签中。

## 安装

- **iOS**：GitHub Actions 的 `iOS IPA (unsigned)` 工作流在 `coda-merge` / `main` 分支自动构建未签名 IPA，下载后用 AltStore / SideStore / LiveContainer 等工具签名侧载。Bundle ID 为 `wow.caicai.coda`，覆盖安装 Coda 时保留登录与资料。
- **Mac**：`bash Scripts/build-app.sh release` 构建 `.app`，或等 Release 标签发布。

## 开发

```sh
swift build          # macOS 构建
swift test           # 测试
make ios-test        # iOS 模拟器测试（需要 Xcode）
```

iOS 工程在 `ios/CodaIOS.xcodeproj`（由 `ios/project.yml` 经 XcodeGen 生成），共享代码是 SwiftPM 包 `CodaCore`（`Sources/Coda`）。流光页接的是 Coda 自带的歌词时钟（`LyricsCursor`），逐字时序、每曲时序偏移与拖动进度自动同步；没有逐字时序的 LRC 会按字均分点亮。

## 许可证

AGPL-3.0，见 [LICENSE](LICENSE) 与 [COPYING](COPYING)。Coda 与 Golia/Folia 均为 AGPL-3.0；第三方组件声明见 [ThirdPartyNotices](ThirdPartyNotices)。
