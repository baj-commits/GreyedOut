#!/usr/bin/env python3
"""Build GreyedOut-vX.Y.Z.zip from the GreyedOut/ addon folder only.

The zip is what players extract into Interface/AddOns/. Repository docs,
tests, tools, and other root files are never included.
"""
from __future__ import annotations

import argparse
import os
import re
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDON_DIR = ROOT / "GreyedOut"
TOC = ADDON_DIR / "GreyedOut_Forever.toc"

# These must never appear in the addon zip, even if someone copies them
# into GreyedOut/ by mistake.
FORBIDDEN_NAMES = {
	"CURSEFORGE.md",
	"DATA_SOURCES.md",
	"TESTING.md",
	"README.md",
	"CHANGELOG.md",
	"LICENSE",
}


def version_from_toc() -> str:
	for line in TOC.read_text(encoding="utf-8").splitlines():
		match = re.match(r"^##\s*Version:\s*(.+)$", line)
		if match:
			return match.group(1).strip()
	raise SystemExit("GreyedOut/GreyedOut_Forever.toc is missing ## Version")


def iter_addon_files():
	for path in sorted(ADDON_DIR.rglob("*")):
		if path.is_file():
			yield path


def assert_addon_only(path: Path) -> None:
	relative = path.relative_to(ROOT).as_posix()
	if path.name in FORBIDDEN_NAMES or path.suffix.lower() == ".md":
		raise SystemExit(f"refusing to package non-addon file: {relative}")
	if ADDON_DIR not in path.parents and path != ADDON_DIR:
		raise SystemExit(f"refusing to package file outside GreyedOut/: {relative}")


def verify_zip(output: Path) -> list[str]:
	with zipfile.ZipFile(output) as zf:
		names = zf.namelist()
	if "GreyedOut/GreyedOut_Forever.toc" not in names:
		raise SystemExit("zip is missing GreyedOut/GreyedOut_Forever.toc")
	for name in names:
		base = os.path.basename(name)
		if not name.startswith("GreyedOut/"):
			raise SystemExit(f"zip entry outside GreyedOut/: {name}")
		if base in FORBIDDEN_NAMES or name.lower().endswith(".md"):
			raise SystemExit(f"zip contains forbidden file: {name}")
	return names


def main() -> None:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("-o", "--output", help="Output zip path")
	args = parser.parse_args()

	if not TOC.is_file():
		raise SystemExit("GreyedOut/GreyedOut_Forever.toc is missing")

	version = version_from_toc()
	output = Path(args.output) if args.output else ROOT / f"GreyedOut-v{version}.zip"
	files = list(iter_addon_files())
	if not files:
		raise SystemExit("GreyedOut/ is empty")

	for path in files:
		assert_addon_only(path)

	if output.exists():
		output.unlink()

	with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as zf:
		for path in files:
			arcname = Path("GreyedOut") / path.relative_to(ADDON_DIR)
			zf.write(path, arcname.as_posix())

	names = verify_zip(output)
	print(f"wrote {output.name} ({len(names)} files)")


if __name__ == "__main__":
	main()
