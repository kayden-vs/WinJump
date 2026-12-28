#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <string>
#include <filesystem>

namespace fs = std::filesystem;

// Start the bundled, unmodified interpreter. No shell, downloads or elevation.
int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    wchar_t path[32768];
    DWORD n = GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
    if (!n || n >= ARRAYSIZE(path)) return 1;
    auto app = fs::path(path).parent_path() / L"app";
    auto exe = app / L"AutoHotkey64.exe";
    auto script = app / L"WinJump.ahk";
    std::wstring cmd = L"\"" + exe.wstring() + L"\" \"" + script.wstring() + L"\" --show";
    STARTUPINFOW startup{sizeof(startup)};
    PROCESS_INFORMATION process{};
    for (auto file : {L"AutoHotkey64.exe", L"WinJump.ahk", L"WinJumpGuard.ahk",
                      L"JumpCore.dll", L"JumpEdge.dll", L"settings.ini"}) {
        if (GetFileAttributesW((app / file).c_str()) == INVALID_FILE_ATTRIBUTES) {
            MessageBoxW(nullptr, L"Use Extract All on the release ZIP. Keep WinJump.exe next to its app folder.",
                        L"WinJump", MB_ICONWARNING);
            return 1;
        }
    }
    if (!CreateProcessW(exe.c_str(), cmd.data(), nullptr, nullptr, FALSE, 0, nullptr,
                        app.c_str(), &startup, &process)) {
        MessageBoxW(nullptr, L"Windows could not start the bundled runtime.", L"WinJump", MB_ICONERROR);
        return 1;
    }
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    return 0;
}
