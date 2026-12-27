# lara-f2 v1.0.23 respring freeze fix

Local fix patch on top of Ping-2o/lara-f2 v1.0.23
(commit `700a522c769bcab6dfee0bcbdd058bc3172b697e`), built unsigned by
`.github/workflows/lara-f2-fix.yml` on this branch. Sign with your own
certificate before installing; bundle id and display name unchanged, so
it overwrites the upstream install. Build number bumped 24 -> 25.

Symptom: after Respring, reopening the app froze on the page where
Respring was tapped (UI rendered, unresponsive, last log line
`[libkrw] rotated daemon connection #5`); only a reboot recovered.
Device: iPhone 16 Pro Max, iOS 27.0.

Fixes in `fix.patch`:

- No foreground auto-reinit of the exploit after a respring (the
  scenePhase background teardown during SpringBoard respawn re-armed
  auto-reinit, and `ds_run` then hung in ANE daemon connection
  rotation). Manual Run Exploit still works and clears the suppression.
- Lifecycle teardown no longer blocks the main thread on a semaphore;
  cleanup runs async with exactly-once completion and the same timeout
  semantics.
- Respring overlay is cleared on scene inactive/background/foreground
  and the WKWebView is dismantled (stopLoading + about:blank).
- Startup profile/offset preparation moved off the main thread
  (autorun modes unchanged); Run refuses until prep completes.
- Foreground self-heal clears a lifecycle teardown stuck over 15 s.
- In-memory log capped (500 entries, 16K per entry) against log floods.

Note: scene-inactive overlay clearing is debounced by 1 s because the
respring payload's `navigator.share()` can make the scene inactive
immediately; clearing unconditionally could dismantle the payload and
weaken the respring itself.

History: this branch previously built a v1.0.16 Simplified-Chinese UI
build (`tools/lara-f2-zh/zh.patch`, removed here; still in git
history). Upstream ships zh-Hans localization since v1.0.17, so only
the fix patch is maintained now.

CI retrigger: previous run 52095068467 was queue-cancelled with no runner assigned.
