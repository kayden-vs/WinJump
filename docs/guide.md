# Using WinJump

[Download the latest ZIP](https://github.com/kayden-vs/WinJump/releases/latest/download/WinJump-windows-x64.zip) · [Back to the README](../README.md)

WinJump targets Windows 11 on x64. Extract the entire archive into a folder you control. Open `WinJump.exe` to show the bar. Clicking away or pressing **Esc** hides it. The notification area icon keeps the shortcuts available.

## Keyboard

| From anywhere | Action |
| --- | --- |
| Ctrl + Alt + Space | Toggle Search |
| Ctrl + Alt + P | Toggle Local Ports |
| Ctrl + Alt + Backspace | Restart WinJump through its companion guard |

| Inside WinJump | Action |
| --- | --- |
| Down or Caps Lock + J | Reveal suggestions from an empty bar, then move down |
| Up or Caps Lock + K | Move up |
| Ctrl + J / K | Move down / up |
| Page Down / Up or Caps Lock + D / U | Move by a page |
| Ctrl + Backspace or Caps Lock + semicolon | Delete a word or selection |
| Tab / Shift + Tab | Next / previous view |
| Ctrl + 1 / 2 / 3 / 4 / 5 | Search / Local Ports / Actions / Clipboard / System |
| Enter | Run, open, or copy the selected result |
| Ctrl + Enter | Show the selected item's options |
| Ctrl + P | Pin or unpin a supported result |
| Ctrl + Shift + C | Copy the selected localhost URL in Local Ports |
| F5 | Refresh this view or request a search index rebuild |
| Esc | Back out of options or close the panel |

Hover over the top bar for view buttons and close. Click the magnifier to return to Search. The mouse wheel moves through results. **Show More** advances the list.

## Website shortcuts

Search for **aliases** or choose **Edit website aliases** from the tray. Add one shortcut per line, then press **Ctrl + S** to save. Delete a line to remove a shortcut. **Esc** cancels your edits.

```text
work = https://example.com/
local api = http://localhost:3000/docs
```

The defaults are `gh`, `gh pr`, `gh issues`, `yt`, `mdn` and `so`. Exact shortcuts take priority in Search and Actions. **Ctrl + P** pins a shortcut. **Ctrl + Enter** offers URL copying and editing.

With Zen installed at `C:\Program Files\Zen Browser\zen.exe`, WinJump uses Windows UI Automation and Zen’s tab search when you launch a shortcut. It checks the active URL and looks for an exact match including the path, query and fragment. If Zen does not show a match, WinJump opens a new tab. If it finds no full Zen window, it requests one. During a Glance transition, WinJump retries Enter once if the same address or tab result is still focused and there has been no further input. If WinJump loses access to the address bar in a full window, it shows a brief retry message. Other installs use the default browser without tab matching.

Saved shortcuts live in `%LOCALAPPDATA%\WinJump\web-aliases.txt`. Avoid secrets in URLs. To restore the defaults, exit WinJump, remove that file and reopen the app.

## Settings

Right-click the tray icon and choose **Edit settings**. This opens `app\settings.ini`. Save it and select **Reload settings** in the tray. If a shortcut is already taken, change it here. Example for **Alt + Space** and the default ports shortcut:

```ini
[Keyboard]
Open=!Space
Ports=^!p
CapsNavigation=1
```

Hotkey modifiers are `^` for Ctrl, `!` for Alt, `+` for Shift, and `#` for the Windows key. Pick two different combinations. Alt + Space can conflict with the Windows system menu or PowerToys. Set `CapsNavigation=0` to keep your existing Caps Lock remaps. The semicolon binding uses the physical US semicolon key position.

## Projects

Use the existing `[Folders]` section. Give `Projects` a single absolute path without quotes.

```ini
[Folders]
Projects=D:\Projects
```

A WSL example for someone using Ubuntu:

```ini
[Folders]
Projects=\\wsl.localhost\Ubuntu\home\yourname\projects
```

Substitute your distro, Linux username and folder. Search for `pj` and press **Ctrl + P** if you want to pin it. The shortcut opens Explorer when selected. It does not add a new directory to the file index. WSL is optional.

## Five views

**Search** combines Start menu and packaged apps, open windows, actions, indexed files, folders, and arithmetic. Use **Ctrl + Enter** to reveal a file or copy its path. Some extensions open with their default app. Others are selected in Explorer. Expressions support parentheses, arithmetic, powers and percentages. Try `250 * 15%`.

**Local Ports** lists TCP listeners on loopback and wildcard addresses. It does not probe servers. Only open HTTP for actual web services. You can copy the URL, port or PID individually. Ending an eligible listener requires confirmation and terminates the process, including its other ports. Save work first. System processes and WSL relays are excluded from that option.

**Actions** includes UUID and timestamp copying, folder shortcuts, window pinning and 13 layouts. For tiling, open WinJump from the window you want to move. Start a shutdown or restart only when ready. Both prompt for confirmation and default to No.

**Clipboard** requires Windows clipboard history, managed with **Win + V**. Search covers the first 2,048 UTF-16 units of each supported text item. Enter copies the full selection. Images and entries above 1,048,576 UTF-16 units are skipped.

**System** refreshes roughly every 1.5 seconds while visible. It shows CPU, memory, C drive space and accessible processes. Press Enter to open Task Manager. Windows may restrict some process information.

## Optional integrations

- In File Explorer, **Ctrl + Alt + C** copies the current folder path. **Ctrl + Alt + Z** opens it in Zed when Zed is installed at `%LOCALAPPDATA%\Programs\Zed\bin\Zed.exe`.
- For **Alt + Shift + 1–9** to move a window to an existing virtual desktop and follow it, get the x64 DLL matching your Windows build from [VirtualDesktopAccessor](https://github.com/Ciantic/VirtualDesktopAccessor/releases). Place `VirtualDesktopAccessor.dll` in `app` and set `VirtualDesktops=1` in the existing `[Integrations]` section. Leave it off if your build is unsupported.

## Privacy

The in-memory index scans names under Start menu Programs, Desktop, Downloads, Documents, Pictures, Music, Videos and the Scripts folder in your profile on fixed drives. Folder traversal has a 30,000-entry budget and a depth limit of eight. Packaged apps are enumerated separately. Hidden, offline and system entries, reparse points, dotfiles and common build folders are skipped. No document contents are indexed. Newly created items can take several minutes to appear.

WinJump stores item identifiers or paths, display names for saved catalog items, launch counts, recent use times and pin order in `%LOCALAPPDATA%\WinJump\usage.tsv`. It does not write searches, clipboard text or system readings to this file. Exit the app before deleting it to reset ranking and pins. Windows controls its own clipboard retention and sync.

Blur uses the Windows compositor. WinJump does not save screen captures. The runtime has no auto-updater. Opening a URL, cloud file or remote folder can cause your browser or Explorer to use the network.

## Verify a download

Download `SHA256SUMS.txt` from the [same release](https://github.com/kayden-vs/WinJump/releases/latest). In Command Prompt, from the download directory, run

```bat
certutil -hashfile WinJump-windows-x64.zip SHA256
```

Compare the full digest. A match checks that you received the published file. It is separate from a publisher signature. The app is unsigned.

## Troubleshooting

- **Nothing opens** — use Extract All, then check that `WinJump.exe` and `app` are side by side. Look for the tray icon under hidden icons.
- **Shortcut conflict** — edit the keyboard settings, save, then reload. If a malformed setting prevents launch, restore `app\settings.ini` from the archive.
- **Missing results** — wait for the first index build or press F5. Check the folders and exclusions above.
- **Solid background** — check Windows Settings → Personalization → Colors → Transparency effects. The compositor may also limit blur on some systems.
- **Frozen panel** — the guard checks responsiveness while the panel is open. Use Ctrl + Alt + Backspace for manual recovery.

## Update or remove

For an update, turn off **Start with Windows** if enabled, choose **Exit WinJump**, extract the new release into a fresh folder and copy over the settings you want. Launch the new version and re-enable startup if desired. Pins and ranking live outside the program folder.

To uninstall, turn off **Start with Windows**, exit from the tray and delete the extracted folder. Optionally delete `%LOCALAPPDATA%\WinJump\usage.tsv`. If you moved the app before disabling startup, remove its WinJump shortcut from `shell:startup` using File Explorer.
