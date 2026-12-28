"""Exercise the published layout, including a path with spaces and a clean profile."""
from pathlib import Path
import hashlib
import os
import subprocess
import tempfile
import zipfile

root = Path(__file__).resolve().parents[1]
dist = root / "dist"
archive = dist / "WinJump-windows-x64.zip"
digest, name = (dist / "SHA256SUMS.txt").read_text().split()
assert archive.name == name and hashlib.sha256(archive.read_bytes()).hexdigest() == digest

with tempfile.TemporaryDirectory(prefix="WinJump test ") as tmp:
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        assert all(n.startswith("WinJump/") and ".." not in Path(n).parts for n in z.namelist())
        assert not any(n.endswith((".log", ".tsv", ".pdb")) for n in z.namelist())
        z.extractall(tmp)
    folder = Path(tmp) / "WinJump"
    app = folder / "app"
    assert (folder / "WinJump.exe").is_file()
    for item in ("WinJump.ahk", "WinJumpGuard.ahk", "settings.ini", "web-aliases.default.txt"):
        assert (app / item).read_bytes() == (root / "src" / item).read_bytes()
    assert not (app / "VirtualDesktopAccessor.dll").exists()
    assert not (app / "web-aliases.txt").exists()
    assert subprocess.run([app / "WinJumpZen.exe", "file:///invalid"], timeout=5).returncode == 2
    env = dict(os.environ, LOCALAPPDATA=str(folder / "profile"))
    for mode in ("--check", "--check-keys"):
        p = subprocess.run([app / "AutoHotkey64.exe", "/ErrorStdOut=UTF-8", app / "WinJump.ahk", mode],
                           cwd=tmp, env=env, encoding="utf-8", capture_output=True, timeout=25)
        print(p.stdout, p.stderr)
        assert p.returncode == 0 and ("PASS" if mode == "--check" else "registered") in p.stdout
    assert not (folder / "profile/WinJump/usage.tsv").exists()
    assert not (folder / "profile/WinJump/web-aliases.txt").exists()
print("Release checks passed")
