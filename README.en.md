# Sonjit (손짓) 0.6.2

[한국어](README.md) · **English**

Sonjit is a free, open-source macOS menu bar app that turns MacBook trackpad gestures into keyboard shortcuts. In Brave or Comet, click the bottom-left corner to open a tab and swipe down with three fingers to close it. You can change either shortcut or disable a gesture in just one app.

**[Download Sonjit 0.6.2 for Mac (DMG)](https://github.com/joseph27900/sonjit/releases/download/v0.6.2/Sonjit-0.6.2-macOS-arm64.dmg)** · [ZIP](https://github.com/joseph27900/sonjit/releases/download/v0.6.2/Sonjit-0.6.2-macOS-arm64.zip) · [Installation](#install-or-update) · [Permissions](#try-gestures-and-set-up-permissions) · [Release notes](https://github.com/joseph27900/sonjit/releases/tag/v0.6.2)

**Requires** an Apple silicon MacBook with a built-in trackpad and macOS 27 or later.

**New in 0.6.2** · Switch between English and Korean in [Settings → Language](#change-the-language) without restarting Sonjit.

![Three fingers swipe left to switch tabs, a bottom-left click opens a new tab, a downward swipe closes it and a right swipe returns to the first tab.](docs/sonjit-gestures-en.gif)

*Illustration of the [default shortcuts](#default-shortcuts) in Brave and Comet.*

<details>
<summary>View global gestures and shortcuts</summary>

![Sonjit 0.6.2 settings window in English, showing global gestures and an example TextEdit profile.](docs/sonjit-en-dashboard.png)

</details>

## Change the language

Click **Settings** at the bottom of the sidebar. Under **Language**, choose **System**, **한국어** or **English**. If Sonjit opens in Korean, click **설정 → 언어 → English**.

- **System** is the default. Sonjit uses whichever comes first in your Mac’s preferred languages, Korean or English. It falls back to English if neither is listed.
- The window, menu bar, gesture editor and permission instructions update immediately. Sonjit remembers your choice the next time you launch it.
- Your shortcuts, app exceptions and login settings stay the same. System Settings and permission dialogs follow the language macOS uses.

<details>
<summary>View the language selector</summary>

![Language selector at the top of Settings with System, 한국어 and English options](docs/sonjit-en-settings.png)

</details>

## Install or update

**Already using 0.6.2? You’re all set.** The DMG and ZIP contain the same app. If you’re updating from an earlier version, first choose **Sonjit → Quit** in the menu bar.

### Install with the DMG

1. [Download the Sonjit 0.6.2 DMG](https://github.com/joseph27900/sonjit/releases/download/v0.6.2/Sonjit-0.6.2-macOS-arm64.dmg) and double-click it in Finder.
2. Drag **손짓** (Sonjit) on the left onto the **Applications** folder on the right. If you’re updating, drag the app to its current folder and choose **Replace**.
3. Once the copy finishes, click the eject button (⏏) next to **Sonjit 0.6.2** in the Finder sidebar.
4. Open **손짓.app** from Applications and [test gestures and set up permissions](#try-gestures-and-set-up-permissions). To reopen the window later, choose **Sonjit → Open Sonjit** in the menu bar.

![DMG installation example. Drag the Sonjit icon labeled 손짓 on the left to the Applications folder on the right.](docs/sonjit-install.png)

### Install with the ZIP

[Download the ZIP](https://github.com/joseph27900/sonjit/releases/download/v0.6.2/Sonjit-0.6.2-macOS-arm64.zip), double-click it to extract `손짓.app`, then move the app to Applications and open it. If you’re updating, replace your existing copy in its current folder.

This build uses an ad hoc signature. If macOS can’t verify the developer, check the source of the download and review [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445) before you proceed.

<details>
<summary>Verify the SHA-256 checksum</summary>

For a file saved in Downloads, run the matching command in Terminal. Compare the first value in the output with the checksum below the command.

**DMG**

```sh
shasum -a 256 ~/Downloads/Sonjit-0.6.2-macOS-arm64.dmg
```

`a7092c4e8c0def7121a32beb40e6d2c59a27b717f53fb6379093d42946b19c1b`

**ZIP**

```sh
shasum -a 256 ~/Downloads/Sonjit-0.6.2-macOS-arm64.zip
```

`dbb7102807bd93297453805f82faac91f993500417bbb1c2ede5edf3af3497bc`

</details>

**Upgrading from 0.6.1** preserves your gestures, per-app exceptions and login settings. If macOS asks you to approve shortcut access again, see [Troubleshooting](#troubleshooting).

**Upgrading from 0.5.0** preserves your shortcuts and app list, even if the list is empty. The first time you edit a gesture, Sonjit saves a separate copy for 0.6.x. Later edits won’t sync between 0.5.0 and 0.6.x.

## Try gestures and set up permissions

1. Select **Gesture Test** in the sidebar. Try a swipe. To test a corner, place the pointer over the Sonjit window and physically click a corner of the trackpad with one finger. Sonjit won’t send shortcuts during the test. Normal clicks and macOS gestures may still take effect.
2. Choose **End Test**. Open **Settings** and find **Send Shortcuts**. Click **Request Permission**. If no prompt appears, choose **Open Settings** in the same row.
3. On macOS 27.3, open **System Settings → Privacy & Security → System & App Protection Override**. Click **+** and select the installed `손짓.app`. On macOS 27.0–27.2, Sonjit directs you to **Accessibility**.
4. Review the scope before you approve. On macOS 27.3, **Bypass System Protections** grants broad control of your Mac and apps, including access to your data and keystrokes. Only grant that access if you trust the app and accept the risks. Limiting access to selected apps may leave shortcut delivery unavailable in this version. See [Apple’s explanation of these permissions](https://support.apple.com/en-us/149699).
5. Return to Sonjit. When **Send Shortcuts** shows **Allowed**, turn on the switch at the top right. Try it in another app with a blank tab or document. Sonjit won’t send shortcuts to its own window.

**Input Monitoring is optional.** Check it if corner clicks fail in other apps. Per-app rules control which shortcuts Sonjit sends. Manage the access macOS grants in System Settings.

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

1. Choose **All Apps** and click a gesture. An unassigned row shows **＋ Assign**.
2. Click the shortcut area, press the key combination and click **Save**. Press Esc on its own to cancel recording.
3. Open the row’s **…** menu to choose **Remove Shortcut** or **Restore Default**. Restore is available for gestures with a built-in shortcut.

## Customize gestures for one app

Click **Add App** and select an application. Choosing an existing app opens its settings. The active app’s rules take priority. Gestures you leave unassigned inherit the global shortcuts.

| Goal | Control in Sonjit |
| --- | --- |
| Assign a shortcut for this app | Click the gesture, record the keys and click **Save** |
| Block one gesture | Open the row’s **… → Disable in This App** |
| Turn that gesture back on | Choose **… → Enable in This App** |
| Clear an override and inherit the global shortcut | Choose **… → Use Global Shortcut** |
| Pause all gestures in this app | Turn off **Use in this app** |
| Remove the app’s rules | Choose **… → Remove App** beside the app name |

### Try it in TextEdit

1. Click **Add App** and select **TextEdit**.
2. Assign **⌘A** to **Bottom-right click** and save. Focus a document with a few lines of text and click the bottom-right corner with one finger. TextEdit should select all the text.
3. To prevent accidental window closures in TextEdit, choose **Three-finger swipe down → … → Disable in This App**. Other gestures still work.
4. Choose **Use Global Shortcut** on each of the two rows to revert the test.

## Start at login

- In **Settings**, turn on **Launch at login**. It’s off by default. If macOS requests approval, click **Open Login Items**. Turn the switch off to unregister.
- **Remember shortcut state** is on by default. Enable shortcuts manually the first time. On subsequent launches Sonjit restores the last on/off state if permission is available.
- Ending a gesture test or closing its window restores the previous mode when permissions allow. Sonjit never restores test mode on launch.

## Troubleshooting

- **Shortcuts stopped after an update.** A changed signature may require fresh approval. Click **Settings → Refresh Status**. If necessary, remove the previous Sonjit entry in System Settings and [add the updated app](#try-gestures-and-set-up-permissions). If you still see **Setup required** after approval, choose **Sonjit → Quit** in the menu bar and reopen the app.
- **A gesture registers but nothing happens.** End test mode. Check the main switch, the app’s **Use in this app** switch and the gesture’s assigned shortcut.
- **macOS also responds to a swipe.** Check System Settings → Trackpad for a system gesture assigned to the same motion.

## Settings and compatibility

Sonjit stores gesture settings locally on your Mac. Both downloads include the MIT license inside the app bundle. Sonjit uses Apple’s private `MultitouchSupport` API for the built-in trackpad. Future macOS updates may affect recognition.

## Build and test

Use Xcode or Apple Command Line Tools with Swift 6.2 or newer and a macOS 27 SDK. Run these commands from the repository root.

```sh
zsh ./test.sh
zsh ./build.sh
```

Tests use temporary settings and a simulated login service. The build produces `build/손짓.app`. To use standalone Command Line Tools, prefix each command with `DEVELOPER_DIR=/Library/Developer/CommandLineTools`.

## License

[MIT License](LICENSE) · Copyright (c) 2026 joseph27900
