<div align="center">

<img src="assets/winjump.svg" alt="" width="74">

# WinJump

**A macOS Spotlight alternative for Windows 11**

Find a file, open an app, or see what's running on port 3000.<br>
One floating search bar, a keyboard shortcut, and your own machine.

[**Download for Windows 11 x64 ↓**](https://github.com/kayden-vs/WinJump/releases/latest/download/WinJump-windows-x64.zip) &nbsp; · &nbsp; [Releases](https://github.com/kayden-vs/WinJump/releases) &nbsp; · &nbsp; [Keyboard guide](docs/guide.md#keyboard)

<img src="docs/images/macos-spotlight-for-windows.png" alt="WinJump Spotlight-style search on Windows 11 showing a pinned Projects folder and fuzzy file matches" width="780">

<kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>Space</kbd> &nbsp; Open from anywhere

</div>

## Start here

1. [Download the portable ZIP](https://github.com/kayden-vs/WinJump/releases/latest/download/WinJump-windows-x64.zip) and choose **Extract All**.
2. Open the extracted **WinJump** folder and double-click **WinJump.exe**. Keep the `app` folder beside it.
3. Type an app name and press **Enter**. Next time, use **Ctrl + Alt + Space**.

No installation, admin rights, or separate AutoHotkey setup required. Right-click the WinJump magnifying glass in the notification area to **Start with Windows**, change shortcuts, or exit.

> The release is unsigned. Windows may show a reputation warning. You can [check the download](docs/guide.md#verify-a-download) or [build from source](CONTRIBUTING.md#build-on-windows). GitHub's green **Code** button downloads source files.

## What's on port 3000?

Press **Ctrl + Alt + P**. Type `3000`, `node`, or a process ID. Hit **Enter** to open a local HTTP server, or **Ctrl + Shift + C** to grab the URL. **Ctrl + Enter** reveals the port, PID, and process actions.

<p align="center">
  <img src="docs/images/local-ports.png" width="700" alt="WinJump Local Ports showing Node, PostgreSQL, Python and Go listeners with process IDs">
</p>

## Type less each time

Press **Down** on an empty search to see suggestions. **Ctrl + P** pins a favorite. WinJump learns from the apps, folders, and actions you launch, so the items you keep reaching for move up.

| Try this | What happens |
| --- | --- |
| Type `wt` | Find Windows Terminal by its initials, if installed. |
| Type `left third` | Move the window you were using into the left third of its screen. |
| Type `copy uuid` | Put a fresh UUID on the clipboard. |
| Type `ram` | Jump to CPU, memory, disk space, and busy processes. |
| Press **Ctrl + 4** | Filter text from Windows clipboard history. |
| Type `restart` | Bring up a confirmation before restarting. |

### Jump back to a tab

On `main`, type **gh pr** for your GitHub pull request inbox or **yt** for YouTube. WinJump asks Zen to switch to an open tab with the same URL before opening another. Type **aliases** to [edit your shortcuts](docs/guide.md#website-shortcuts). This feature is pending the next release.

### One less trip to Calculator

Type an expression and press **Enter** to copy the answer.

<p align="center">
  <img src="docs/images/calculator.png" width="700" alt="Calculating 2450 times 1.18 in WinJump and copying the result 2891">
</p>

## Make it yours

Use **Tab** to cycle through Search, Local Ports, Actions, Clipboard and System. **Ctrl + 1** through **Ctrl + 5** jump directly to a view. Prefer home-row navigation? **Caps Lock + J / K** moves the selection while WinJump is open.

[Set your own shortcut](docs/guide.md#settings) · [Add a local or WSL projects folder](docs/guide.md#projects) · [See every shortcut](docs/guide.md#keyboard)

<details>
<summary><strong>See the full suggestions panel</strong></summary>

<img src="docs/images/suggestions.png" width="700" alt="A configured Projects shortcut pinned over frequently used actions in the frosted search panel">

Screenshots use sample folders and listeners. The Projects shortcut is optional.

</details>

## Where does my data go?

WinJump searches locally. Its file index lives in memory. It saves pins, launch counts, paths, and timestamps in `%LOCALAPPDATA%\WinJump\usage.tsv`. Clipboard text comes from Windows history when you open that view. WinJump has no account, analytics service, or cloud index.

[Privacy and indexing](docs/guide.md#privacy) · [Troubleshooting](docs/guide.md#troubleshooting) · [Update or uninstall](docs/guide.md#update-or-remove)

---

Built with **C++20** and **AutoHotkey v2**. [Contribute](CONTRIBUTING.md) · [Report a bug](https://github.com/kayden-vs/WinJump/issues/new) · [MIT](LICENSE) · [Third-party notices](THIRD_PARTY.md)

WinJump is independent of Apple and Microsoft.
