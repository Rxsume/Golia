# lara-f2 中文版构建

基于 Ping-2o/lara-f2 v1.0.16（commit `cacde09807e8587afd95873d1b142ec99e0a093c`）
的简体中文界面版。`zh.patch` 只翻译用户可见的 UI 文案（界面、弹窗、状态提示），
日志保持英文，方便对照上游排查；文件路径、key、Bundle ID、版本号均未改动。

构建由 `.github/workflows/lara-f2-zh.yml` 完成：在 macOS runner 上拉取上游
固定 commit、应用 `zh.patch`、无签名编译、ldid 写入上游 entitlements、
打包为 `lara-f2-v1.0.16-zh.ipa` 并上传为 workflow artifact。
产物为未签名 IPA，需用自己的证书/侧载工具签名安装。

上游更新时：更新 workflow 里的 `UPSTREAM_SHA` / `VERSION`，把 `zh.patch`
rebase 到新版本后推送本分支即可重新构建。
