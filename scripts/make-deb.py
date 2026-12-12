#!/usr/bin/env python3
"""Build a minimal .deb without dpkg.

Usage:
    make-deb.py --app PATH --version 1.0.0 --variant rootless|roothide --output FILE
"""

import argparse
import gzip
import io
import os
import shutil
import stat
import tarfile
import tempfile
from pathlib import Path

PACKAGE = "app.otracker.ios"
MAINTAINER = "Otracker contributors <noreply@users.noreply.github.com>"

POSTINST = """#!/bin/sh
for u in /var/jb/usr/bin/uicache /usr/bin/uicache; do
  if [ -x "$u" ]; then
    "$u" -a >/dev/null 2>&1 || true
  fi
done
exit 0
"""


def control_file(version: str, variant: str) -> str:
    arch = "iphoneos-arm64" if variant == "rootless" else "iphoneos-arm64e"
    return (
        f"Package: {PACKAGE}\n"
        "Name: Otracker\n"
        f"Version: {version}\n"
        f"Architecture: {arch}\n"
        "Description: Native OpenCode client for jailbroken iOS\n"
        f"Maintainer: {MAINTAINER}\n"
        "Author: Otracker contributors\n"
        "Section: Utilities\n"
        "Depends: firmware (>= 15.0)\n"
        "Tag: role::hacker\n"
    )


def add_tree(tar: tarfile.TarFile, source: Path, arc_root: str) -> None:
    for path in sorted(source.rglob("*")):
        if path.name == ".DS_Store":
            continue
        rel = path.relative_to(source).as_posix()
        arcname = f"./{arc_root}/{rel}" if arc_root else f"./{rel}"
        info = tar.gettarinfo(str(path), arcname)
        info.uid = 0
        info.gid = 0
        info.uname = "root"
        info.gname = "wheel"
        info.mtime = 0
        if path.is_dir():
            info.mode = 0o755
            tar.addfile(info)
        else:
            info.mode = 0o755 if os.access(path, os.X_OK) else 0o644
            with open(path, "rb") as handle:
                tar.addfile(info, handle)


def write_tar_gz(files: list[tuple[str, bytes, int]]) -> bytes:
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w") as tar:
        for name, data, mode in files:
            info = tarfile.TarInfo(name)
            info.size = len(data)
            info.mode = mode
            info.uid = 0
            info.gid = 0
            info.uname = "root"
            info.gname = "wheel"
            info.mtime = 0
            tar.addfile(info, io.BytesIO(data))
    return gzip.compress(buffer.getvalue(), mtime=0)


def ar_entry(name: str, payload: bytes) -> bytes:
    header = (
        f"{name:<16}"
        f"{0:<12}"
        f"{0:<6}"
        f"{0:<6}"
        f"{'100644':<8}"
        f"{len(payload):<10}"
        "`\n"
    ).encode("ascii")
    body = payload if len(payload) % 2 == 0 else payload + b"\n"
    return header + body


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", required=True, help="Path to Otracker.app")
    parser.add_argument("--version", required=True)
    parser.add_argument("--variant", choices=["rootless", "roothide"], required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    app = Path(args.app).resolve()
    if not app.is_dir():
        raise SystemExit(f"app bundle not found: {app}")

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        arc_root = "var/jb/Applications" if args.variant == "rootless" else "Applications"
        target_dir = root / arc_root
        target_dir.mkdir(parents=True)

        shutil.copytree(app, target_dir / app.name, symlinks=True)

        debian = root / "DEBIAN"
        debian.mkdir()
        (debian / "control").write_text(control_file(args.version, args.variant))
        postinst = debian / "postinst"
        postinst.write_text(POSTINST)
        postinst.chmod(0o755)

        data_buffer = io.BytesIO()
        with tarfile.open(fileobj=data_buffer, mode="w") as tar:
            add_tree(tar, target_dir, arc_root)
        data_tar = gzip.compress(data_buffer.getvalue(), mtime=0)

        control_tar = write_tar_gz(
            [
                ("./control", (debian / "control").read_bytes(), 0o644),
                ("./postinst", POSTINST.encode(), 0o755),
            ]
        )

        output = Path(args.output)
        output.parent.mkdir(parents=True, exist_ok=True)
        with open(output, "wb") as handle:
            handle.write(b"!<arch>\n")
            handle.write(ar_entry("debian-binary", b"2.0\n"))
            handle.write(ar_entry("control.tar.gz", control_tar))
            handle.write(ar_entry("data.tar.gz", data_tar))

        print(f"wrote {output} ({output.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
