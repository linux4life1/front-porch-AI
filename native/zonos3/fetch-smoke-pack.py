#!/usr/bin/env python3
# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later

import argparse
import hashlib
import shutil
from pathlib import Path
from urllib.request import urlopen

REVISION = "2921b8821772b0bd10a04456863d21abf9d2f283"
BASE = f"https://huggingface.co/Zyphra/ZONOS3-Mini/resolve/{REVISION}"
VOICES = {
    "savannah.embedding.npy": (
        "gguf/voices/English/Savannah_en-American_F_1.embedding.npy",
        "dd81587e66f96fb62da47ef13d5d867de464ca386a83f01b4403cdd19629ca6c",
    ),
    "wyatt.embedding.npy": (
        "gguf/voices/English/Wyatt_en-American_M_1.embedding.npy",
        "b39d377b653ebaca6bbd4ecd13c382fe16d81f0cfae27217d9b626e5589a0511",
    ),
}


def matches(path, expected):
    if not path.is_file():
        return False
    with path.open("rb") as data:
        return hashlib.file_digest(data, "sha256").hexdigest() == expected


def fetch(pack, name, remote, expected):
    dest = pack / name
    if matches(dest, expected):
        return
    partial = dest.with_suffix(".partial")
    print(f"Fetching {name}", flush=True)
    try:
        with urlopen(f"{BASE}/{remote}", timeout=90) as response, partial.open("wb") as out:
            shutil.copyfileobj(response, out)
        if not matches(partial, expected):
            raise RuntimeError(f"SHA-256 mismatch for {name}")
        partial.replace(dest)
    finally:
        partial.unlink(missing_ok=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("pack", type=Path)
    pack = cli.parse_args().pack.resolve()
    pack.mkdir(parents=True, exist_ok=True)
    model_hashes = Path(__file__).with_name("models.sha256")
    for line in model_hashes.read_text(encoding="utf-8").splitlines():
        digest, filename = line.split()
        fetch(pack, filename, f"gguf/{filename}", digest)
    for filename, (remote, digest) in VOICES.items():
        fetch(pack, filename, remote, digest)
