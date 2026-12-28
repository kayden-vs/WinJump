# Working on WinJump

For a bug, include your Windows build, display scale, the shortcut or search you tried, and the result. Remove any private clipboard contents, window titles, project paths and process details from screenshots.

## Build on Windows

Use an x64 machine with Windows 11, Visual Studio 2022 Build Tools (Desktop development with C++, MSVC v143 and a Windows 11 SDK including C++/WinRT), and Python 3.10 or later on PATH. From Command Prompt at the repo root, run

```bat
build.cmd
python tests\release.py
```

The build finds MSVC with vswhere, compiles the launcher and native libraries, downloads the [official AutoHotkey v2.0.28 ZIP](https://github.com/AutoHotkey/AutoHotkey/releases/tag/v2.0.28) and verifies its pinned SHA-256 before extraction. For an offline build, put the same archive at `.cache\AutoHotkey_2.0.28.zip`. Python uses only the standard library.

Outputs are `dist\WinJump-windows-x64.zip` and `dist\SHA256SUMS.txt`. Extract into a new directory. Exit any other copy before testing shortcuts. The build uses an explicit list of files so developer settings and local profiles stay out of the release.

## Map of the code

| Location | Responsibility |
| --- | --- |
| `src/WinJump.ahk` | Hotkeys, search UI, actions, pins and local ranking |
| `src/WinJumpGuard.ahk` | Checks responsiveness and provides emergency restart |
| `src/native/Launcher.cpp` | Starts the packaged interpreter with the script and `--show` |
| `src/native/JumpCore.cpp` | Catalog, scoring, math, clipboard history and process metrics |
| `src/native/JumpEdge.cpp`, `Frost.cpp`, `icons.inc` | Cached contours, compositor blur and background icon lookups |
| `src/native/Typography.cpp` | DirectWrite text rendering, private Inter fonts and native edit integration |
| `tools/package.py` | Runtime verification, clean staging and portable ZIP |
| `tests/release.py` | Integrity, layout, script and keyboard checks in a fresh directory |

## Before submitting

- Keep filesystem enumeration and slow Windows calls off the keystroke path.
- Check compact and expanded views on dark and light backgrounds. Test typing, rapid wheel input, Tab, Caps Lock + J/K, Escape and clicking away.
- Verify an empty clipboard, unavailable optional integrations and a machine with no local listeners. Keep power and process termination behind explicit confirmation.
- Use sample data for documentation. Include a brief description of the change and how you tested it.

For a release, upload the ZIP, checksums and corresponding AutoHotkey source archive to the same GitHub release. Keep the portable filename stable for the README download link. Update the version resource, notices and changelog when cutting a new version.
