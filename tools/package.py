"""Assemble a clean portable release using only explicit inputs."""
import hashlib
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from urllib.request import urlopen
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
DIST = ROOT / "dist"
VERSION = "2.0.28"
ARCHIVE = f"AutoHotkey_{VERSION}.zip"
URL = f"https://github.com/AutoHotkey/AutoHotkey/releases/download/v{VERSION}/{ARCHIVE}"
EXPECTED = "b63be7548792b4ad0dfe424d91cc69376694ed2f758245b7a75a0c77d693b478"


def runtime():
    path = ROOT / ".cache" / ARCHIVE
    if not path.is_file():
        path.parent.mkdir(exist_ok=True)
        with urlopen(URL, timeout=120) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != EXPECTED:
            raise ValueError("Unexpected AutoHotkey archive. Check the pinned release.")
        path.write_bytes(data)
    if hashlib.sha256(path.read_bytes()).hexdigest() != EXPECTED:
        raise ValueError(f"Bad archive digest. Remove {path} and retry.")
    return ZipFile(path)


def assemble(folder):
    app = folder / "app"
    app.mkdir(parents=True)
    with runtime() as bundle:
        (app / "AutoHotkey64.exe").write_bytes(bundle.read("AutoHotkey64.exe"))
        (app / "AutoHotkey-license.txt").write_bytes(bundle.read("license.txt"))
    for name in ("WinJump.ahk", "WinJumpGuard.ahk", "settings.ini", "web-aliases.default.txt"):
        shutil.copyfile(ROOT / "src" / name, app / name)
    for name in ("Inter-Regular.ttf", "Inter-Medium.ttf", "InterDisplay-Medium.ttf", "Inter-OFL.txt"):
        shutil.copyfile(ROOT / "assets/fonts" / name, app / name)
    for name in ("JumpCore.dll", "JumpEdge.dll", "JumpType.dll", "WinJumpZen.exe"):
        shutil.copyfile(BUILD / name, app / name)
    shutil.copyfile(BUILD / "WinJump.exe", folder / "WinJump.exe")
    for name in ("LICENSE", "THIRD_PARTY.md", "START-HERE.txt"):
        shutil.copyfile(ROOT / name, folder / name)
    exe = app / "AutoHotkey64.exe"
    for script in ("WinJump.ahk", "WinJumpGuard.ahk"):
        subprocess.run([exe, "/ErrorStdOut=UTF-8", "/Validate", app / script], check=True, timeout=20)
    result = subprocess.run([exe, "/ErrorStdOut=UTF-8", app / "WinJump.ahk", "--check"],
                            capture_output=True, timeout=30, encoding="utf-8")
    print(result.stdout, result.stderr)
    if result.returncode or "PASS" not in result.stdout:
        raise RuntimeError("WinJump self-test failed")


def main():
    DIST.mkdir(exist_ok=True)
    release = DIST / "WinJump-windows-x64.zip"
    with TemporaryDirectory(dir=BUILD) as tmp:
        folder = Path(tmp) / "WinJump"
        assemble(folder)
        with ZipFile(release, "w", compression=ZIP_DEFLATED, compresslevel=9) as out:
            for item in sorted(folder.rglob("*")):
                if item.is_file():
                    out.write(item, item.relative_to(tmp))
    checksum = hashlib.sha256(release.read_bytes()).hexdigest()
    (DIST / "SHA256SUMS.txt").write_text(f"{checksum}  {release.name}\n", encoding="ascii")
    print(release, checksum)


if __name__ == "__main__":
    main()
