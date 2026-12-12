# Sonjit (손짓) 0.6.1

[한국어](README.md) · **English**

Sonjit is a free, open-source macOS menu bar app that turns MacBook trackpad gestures into keyboard shortcuts. In Brave or Comet, click the bottom-left corner to open a tab and swipe down with three fingers to close it. You can change either shortcut or disable a gesture in just one app.

**[Download Sonjit 0.6.1 for Mac (.zip)](https://github.com/joseph27900/sonjit/releases/download/v0.6.1/Sonjit-0.6.1-macOS-arm64.zip)** · [Release notes in Korean](https://github.com/joseph27900/sonjit/releases/tag/v0.6.1) · [Installation](#install-or-update) · [Permissions](#try-gestures-and-set-up-permissions)

**Requires** an Apple silicon MacBook with a built-in trackpad running macOS 27 or later. The app interface is in **Korean**. This guide includes the labels you’ll see on screen.

![Three fingers swipe left to switch tabs, a bottom-left click opens a new tab, a downward swipe closes it and a right swipe returns to the first tab.](docs/sonjit-gestures-en.gif)

*Illustration of the [default shortcuts](#default-shortcuts) in Brave and Comet.*

<details>
<summary>View the Sonjit settings window</summary>

![Sonjit 0.6.1 settings window in Korean, showing global gestures and an example TextEdit profile.](docs/sonjit-dashboard.png)

</details>

## What changed in 0.6.1

- Pointer movement and scrolling require less work. Sonjit now sends a swipe to the main thread only after it recognizes the gesture.
- Closing the settings window releases the memory its views used. Reopen it during the same session and Sonjit remembers the window size, position and selected app.
- Your gestures, per-app exceptions and login settings carry over from 0.6.0.

## Install or update

1. Download `Sonjit-0.6.1-macOS-arm64.zip` using the link above and double-click it in Finder.
2. Move `손짓.app` to **Applications**. To update, first choose **손짓 → 종료** (Quit) in the menu bar, then replace the old app in its original location.
3. Open **손짓** from Applications. If you close the window, use **손짓 → 손짓 열기** (Open Sonjit) in the menu bar to bring it back.

This build uses an ad hoc signature. If macOS can’t verify the developer, check the source of the download and review [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445) before you proceed.

<details>
<summary>Verify the SHA-256 checksum for 0.6.1</summary>

If the ZIP is in Downloads, run this command in Terminal.

```sh
shasum -a 256 ~/Downloads/Sonjit-0.6.1-macOS-arm64.zip
```

The first value should match `290d67c0fd92d0bbc4f342d2b202bea25230e6689dff02a7e8fcf507432f5a2c`.

</details>

**Upgrading from 0.5.0** preserves your shortcuts and app list, even if the list is empty. The first time you edit a gesture, Sonjit saves a separate copy for 0.6.x. Later edits won’t sync between 0.5.0 and 0.6.x.

## Try gestures and set up permissions

1. Select **인식 테스트** (Test gestures) in the sidebar. Try a swipe. To test a corner, place the pointer over the Sonjit window and physically click a corner of the trackpad with one finger. Sonjit won’t send shortcuts during the test. Normal clicks and macOS gestures may still take effect.
2. Choose **테스트 종료** (End test). Open **설정** (Settings) and find **단축키 실행** (Send shortcuts). Click **권한 요청** (Request permission). If no prompt appears, choose **설정 열기** (Open Settings) in the same row.
3. On macOS 27.3, open **System Settings → Privacy & Security → System & App Protection Override**. Click **+** and select the installed `손짓.app`. On macOS 27.0–27.2, Sonjit directs you to **Accessibility**.
4. Review the scope before you approve. On macOS 27.3, **Bypass System Protections** grants broad control of your Mac and apps, including access to your data and keystrokes. Only grant that access if you trust the app and accept the risks. Limiting access to selected apps may leave shortcut delivery unavailable in this version. See [Apple’s explanation of these permissions](https://support.apple.com/en-us/149699).
5. Return to Sonjit. When **단축키 실행** shows **허용됨** (Allowed), turn on the switch at the top right. Try it in another app with a blank tab or document. Sonjit won’t send shortcuts to its own window.

**Input Monitoring (입력 모니터링) is optional.** Check it if corner clicks fail in other apps. Per-app rules control which shortcuts Sonjit sends. Manage the access macOS grants in System Settings.

## Default shortcuts

| Scope | Trackpad gesture | Shortcut | Action |
| --- | --- | --- | --- |
| All apps | Swipe down with three fingers | ⌘W | Close the current tab or window |
| All apps | Swipe down with four fingers | ⌘M | Minimize the current window |
| All apps | Click the top-left corner | ⌘Q | Quit the active app |
| All apps | Click the top-right corner | ⇧⌘5 | Open the macOS screenshot controls |
| Brave and Comet | Swipe left with three fingers | ⌥⌘→ | Next tab |
| Brave and Comet | Swipe right with three fingers | ⌥⌘← | Previous tab |
| Brave and Comet | Click the bottom-left corner | ⌘T | New tab |

⌘ Command · ⌥ Option · ⇧ Shift

## Edit a global gesture

1. Choose **모든 앱** (All apps) and click a gesture. An unassigned row shows **＋ 지정** (Assign).
2. Click the shortcut area, press the key combination and click **저장** (Save). Press Esc on its own to cancel recording.
3. Open the row’s **…** menu to choose **단축키 삭제** (Remove shortcut) or **기본값 복원** (Restore default). Restore is available for gestures with a built-in shortcut.

## Customize gestures for one app

Click **앱 추가** (Add app) and select an application. Choosing an existing app opens its settings. The active app’s rules take priority. Gestures you leave unassigned inherit the global shortcuts.

| Goal | Control in Sonjit |
| --- | --- |
| Assign a shortcut for this app | Click the gesture, record the keys and click **저장** |
| Block one gesture | Open the row’s **… → 이 앱에서 끄기** |
| Turn that gesture back on | Choose **… → 이 앱에서 다시 켜기** |
| Clear an override and inherit the global shortcut | Choose **… → 전역 설정 사용** |
| Pause all gestures in this app | Turn off **이 앱에서 사용** |
| Remove the app’s rules | Choose **… → 앱 제거** beside the app name |

### Try it in TextEdit

1. Click **앱 추가** and select **TextEdit**.
2. Assign **⌘A** to **오른쪽 아래 클릭** (bottom-right click) and save. Focus a document with a few lines of text and click the bottom-right corner with one finger. TextEdit should select all the text.
3. To prevent accidental window closures in TextEdit, choose **세 손가락 아래 → … → 이 앱에서 끄기**. Other gestures still work.
4. Choose **전역 설정 사용** on each of the two rows to revert the test.

## Start at login

- In **설정**, turn on **로그인 시 손짓 실행** (Launch at login). It’s off by default. If macOS requests approval, click **로그인 항목 열기** (Open Login Items). Turn the switch off to unregister.
- **단축키 상태 기억** (Remember shortcut state) is on by default. Enable shortcuts manually the first time. On subsequent launches Sonjit restores the last on/off state if permission is available.
- Ending a gesture test or closing its window restores the previous mode when permissions allow. Sonjit never restores test mode on launch.

## Troubleshooting

- **Shortcuts stopped after an update.** A changed signature may require fresh approval. Click **설정 → 상태 새로고침** (Refresh status). If necessary, remove the previous Sonjit entry in System Settings, add the installed app again, review the permission request and restart Sonjit.
- **A gesture registers but nothing happens.** End test mode. Check the main switch, the app’s **이 앱에서 사용** switch and the gesture’s assigned shortcut.
- **macOS also responds to a swipe.** Check System Settings → Trackpad for a system gesture assigned to the same motion.

## Settings and compatibility

Sonjit stores gesture settings locally on your Mac. The installation ZIP contains the app and its MIT license. Sonjit uses Apple’s private `MultitouchSupport` API for the built-in trackpad. Future macOS updates may affect recognition.

## Build and test

Use Xcode or Apple Command Line Tools with Swift 6.2 or newer and a macOS 27 SDK. Run these commands from the repository root.

```sh
zsh ./test.sh
zsh ./build.sh
```

Tests use temporary settings and a simulated login service. The build produces `build/손짓.app`. To use standalone Command Line Tools, prefix each command with `DEVELOPER_DIR=/Library/Developer/CommandLineTools`.

## License

[MIT License](LICENSE) · Copyright (c) 2026 joseph27900
