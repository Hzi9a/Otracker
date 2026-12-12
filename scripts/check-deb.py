#!/usr/bin/env python3
"""Structural check for the .deb files produced by make-deb.py."""

import argparse
import gzip
import io
import tarfile
from pathlib import Path

MAGIC = b"!<arch>\n"


def ar_members(data: bytes) -> dict[str, bytes]:
    assert data.startswith(MAGIC), "missing ar signature"
    offset = len(MAGIC)
    members: dict[str, bytes] = {}
    while offset < len(data):
        header = data[offset:offset + 60]
        assert len(header) == 60, "truncated ar header"
        name = header[0:16].decode("ascii").strip()
        size = int(header[48:58].decode("ascii").strip())
        offset += 60
        members[name] = data[offset:offset + size]
        offset += size + (size % 2)
    return members


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("debs", nargs="+")
    args = parser.parse_args()

    for raw in args.debs:
        path = Path(raw)
        members = ar_members(path.read_bytes())
        assert set(members) == {"debian-binary", "control.tar.gz", "data.tar.gz"}, members.keys()
        assert members["debian-binary"] == b"2.0\n"

        with tarfile.open(fileobj=io.BytesIO(members["control.tar.gz"]), mode="r:gz") as control:
            names = control.getnames()
            assert "./control" in names, names
            text = control.extractfile("./control").read().decode()
            for field in ("Package:", "Version:", "Architecture:", "Description:"):
                assert field in text, field

        with tarfile.open(fileobj=io.BytesIO(members["data.tar.gz"]), mode="r:gz") as data_tar:
            names = data_tar.getnames()
            assert any(name.rstrip("/").endswith("/Otracker.app") for name in names), names[:5]
            assert any(name.rstrip("/").endswith("/Otracker.app/Otracker") for name in names), names[:5]

        print(f"ok {path}")


if __name__ == "__main__":
    main()
