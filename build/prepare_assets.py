#!/usr/bin/env python3
"""Prepare game data and 64 KB-aligned ELF link objects from an original
copy of Dot Valley (VALLEY.EXE + TITELD.CVS).

No original game assets are distributed with this repository. Supply your own
directory containing VALLEY.EXE and TITELD.CVS before building.
"""
import argparse
import gzip
import hashlib
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

EXPECTED_EXE_SHA256 = "3107f266f262e4ae68b93c7fed7e1c9f87d698f586687a4b691630d079283658"
EXPECTED_TITELD_SHA256 = "3b45b7e01f6671d49bf126d55aea2b4c429dab50c4794b77df1840bc732351ed"

# (bank_name, symbol, obj_filename, img_offset, payload_len, prologue_bytes)
BANKS = [
    ("U1",   "U1Data",        "U1OBJ.OBJ", 0x06340, 32000, 0x30),
    ("U2",   "U2Data",        "U2OBJ.OBJ", 0x0E070, 32000, 0x30),
    ("U3",   "U3Data",        "U3OBJ.OBJ", 0x15DA0, 32000, 0x30),
    ("U4",   "U4Data",        "U4OBJ.OBJ", 0x1DAD0, 32768, 0x30),
    ("U5",   "U5Data",        "U5OBJ.OBJ", 0x25B00, 32000, 0x30),
    ("U6",   "U6Data",        "U6OBJ.OBJ", 0x2D830, 38336, 0x30),
    ("ERRB", "ErrScreenData", "ERRB.OBJ",  0x0536D,  4000, 0x00),
]

CONSOLE_FONT_CANDIDATES = [
    "/usr/share/consolefonts/Uni2-VGA16.psf.gz",
    "/usr/share/consolefonts/Uni1-VGA16.psf.gz",
    "/usr/share/consolefonts/Lat15-VGA16.psf.gz",
    "/usr/share/kbd/consolefonts/default8x16.psfu.gz",
]


def find_file_ci(directory: Path, name: str) -> Path | None:
    target = name.lower()
    if not directory.is_dir():
        return None
    for entry in directory.iterdir():
        if entry.is_file() and entry.name.lower() == target:
            return entry
    return None


def build_elf_bank(name: str, sym: str, obj_path: Path, payload: bytes, pre: int, scratch: Path) -> None:
    staged = scratch / f"{name}.BIN"
    staged.write_bytes(b"\x00" * pre + payload)
    page_sym = f"VpBankPage_{name}"
    subprocess.run(
        [
            "objcopy",
            "-I", "binary",
            "-O", "elf64-x86-64",
            "-B", "i386:x86-64",
            "--redefine-sym", f"_binary_{name}_BIN_start={page_sym}",
            "--add-symbol", f"{sym}=.data:{pre}",
            staged.name,
            str(obj_path),
        ],
        cwd=scratch,
        check=True,
    )
    subprocess.run(
        ["objcopy", "--set-section-alignment", ".data=65536", str(obj_path)],
        check=True,
    )


def extract_cp437_font_from_psf(psf_path: Path) -> bytes | None:
    raw = gzip.open(psf_path, "rb").read() if psf_path.suffix == ".gz" else psf_path.read_bytes()
    if len(raw) < 4:
        return None

    magic16 = struct.unpack_from("<H", raw, 0)[0]
    uni_map: dict[int, int] = {}

    if magic16 == 0x0436:
        # PSF1
        _, mode, charsize = struct.unpack_from("<HBB", raw, 0)
        if charsize != 16:
            return None
        nglyphs = 512 if (mode & 1) else 256
        glyph_off = 4
        bpg = 16
        if mode & 2:
            pos = glyph_off + nglyphs * bpg
            for idx in range(nglyphs):
                in_seq = False
                while pos + 2 <= len(raw):
                    code = struct.unpack_from("<H", raw, pos)[0]
                    pos += 2
                    if code == 0xFFFF:
                        break
                    if code == 0xFFFE:
                        in_seq = True
                        continue
                    if not in_seq:
                        uni_map.setdefault(code, idx)
    elif len(raw) >= 32 and struct.unpack_from("<I", raw, 0)[0] == 0x864AB572:
        # PSF2
        _, _, hdr_sz, flags, nglyphs, bpg, height, width = struct.unpack_from("<8I", raw, 0)
        if height != 16 or width != 8 or bpg != 16:
            return None
        glyph_off = hdr_sz
        if flags & 1:
            tbl = raw[hdr_sz + nglyphs * bpg :]
            idx = 0
            pos = 0
            while pos < len(tbl) and idx < nglyphs:
                end = tbl.find(b"\xff", pos)
                if end < 0:
                    break
                base = tbl[pos:end].split(b"\xfe")[0]
                for ch in base.decode("utf-8", errors="ignore"):
                    uni_map.setdefault(ord(ch), idx)
                idx += 1
                pos = end + 1
    else:
        return None

    out = bytearray(256 * 16)
    for b in range(256):
        cp = ord(bytes([b]).decode("cp437"))
        idx = uni_map.get(cp, b if b < nglyphs else 0)
        start = glyph_off + idx * bpg
        if start + 16 <= len(raw):
            out[b * 16 : (b + 1) * 16] = raw[start : start + 16]
    return bytes(out)


def prepare_biosfont(orig_dir: Path, data_dir: Path) -> None:
    dst = data_dir / "BIOSFONT.BIN"
    src = find_file_ci(orig_dir, "BIOSFONT.BIN")
    if src is not None:
        shutil.copy2(src, dst)
        print(f"Copied BIOSFONT.BIN from {src}")
        return
    for cand in CONSOLE_FONT_CANDIDATES:
        p = Path(cand)
        if p.is_file():
            font = extract_cp437_font_from_psf(p)
            if font and len(font) == 4096:
                dst.write_bytes(font)
                print(f"Generated data/BIOSFONT.BIN (4096 B) from {p}")
                return
    print("warning: could not locate a system 8x16 VGA console font; text-mode screens require data/BIOSFONT.BIN",
          file=sys.stderr)


def main() -> int:
    ap = argparse.ArgumentParser(description="Prepare Dot Valley data & link objects from original game files")
    ap.add_argument("orig_dir", help="Directory containing original VALLEY.EXE and TITELD.CVS")
    ap.add_argument("--allow-mismatch", action="store_true",
                    help="Proceed even if SHA-256 differs from the known 1993 release")
    args = ap.parse_args()

    repo = Path(__file__).resolve().parent.parent
    orig_dir = Path(args.orig_dir)
    pas_dir = repo / "pas"
    data_dir = repo / "data"

    if shutil.which("objcopy") is None:
        print("error: objcopy (binutils) not found in PATH", file=sys.stderr)
        return 1

    exe_path = find_file_ci(orig_dir, "VALLEY.EXE")
    titeld_path = find_file_ci(orig_dir, "TITELD.CVS")
    if exe_path is None:
        print(f"error: VALLEY.EXE not found in {orig_dir}", file=sys.stderr)
        return 1
    if titeld_path is None:
        print(f"error: TITELD.CVS not found in {orig_dir}", file=sys.stderr)
        return 1

    exe = exe_path.read_bytes()
    if len(exe) < 28 or exe[:2] != b"MZ":
        print(f"error: {exe_path} is not a valid DOS MZ executable", file=sys.stderr)
        return 1

    exe_sha = hashlib.sha256(exe).hexdigest()
    if exe_sha != EXPECTED_EXE_SHA256 and not args.allow_mismatch:
        print(f"error: unexpected VALLEY.EXE SHA-256:\n  got:      {exe_sha}\n  expected: {EXPECTED_EXE_SHA256}",
              file=sys.stderr)
        return 1

    titeld = titeld_path.read_bytes()
    titeld_sha = hashlib.sha256(titeld).hexdigest()
    if titeld_sha != EXPECTED_TITELD_SHA256 and not args.allow_mismatch:
        print(f"error: unexpected TITELD.CVS SHA-256:\n  got:      {titeld_sha}\n  expected: {EXPECTED_TITELD_SHA256}",
              file=sys.stderr)
        return 1

    hdr_size = struct.unpack_from("<H", exe, 8)[0] * 16
    img = exe[hdr_size:]

    data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="vp_banks_") as tmp:
        scratch = Path(tmp)
        for name, sym, obj_name, img_off, length, pre in BANKS:
            end = img_off + length
            if end > len(img):
                print(f"error: {exe_path} image too small for {name}", file=sys.stderr)
                return 1
            payload = img[img_off:end]
            if name != "ERRB":
                (data_dir / f"{name}.BIN").write_bytes(payload)
            build_elf_bank(name, sym, pas_dir / obj_name, payload, pre, scratch)

    (data_dir / "TITELD.CVS").write_bytes(titeld)
    prepare_biosfont(orig_dir, data_dir)
    print(f"Prepared 7 ELF link objects in {pas_dir} and runtime data in {data_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
