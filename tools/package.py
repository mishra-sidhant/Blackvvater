"""Build a reproducible runtime ZIP. Run after importing the source project in Godot."""
from hashlib import sha256
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


def main():
    root = Path(__file__).resolve().parents[1]
    addon = root / "addons" / "mire"
    output = root / "dist"
    output.mkdir(exist_ok=True)
    (output / ".gdignore").touch()
    target = output / "blackvvater-addon.zip"
    tmp = target.with_suffix(".tmp")
    with ZipFile(tmp, "w") as archive:
        for path in sorted(addon.rglob("*")):
            if not path.is_file() or any(part.startswith(".") for part in path.relative_to(addon).parts):
                continue
            entry = ZipInfo(path.relative_to(root).as_posix(), date_time=(2026, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, path.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=6)
    with ZipFile(tmp) as archive:
        assert archive.testzip() is None
        assert {"addons/mire/mire.tscn", "addons/mire/LICENSE.txt", "addons/mire/CREDITS.md"} <= set(archive.namelist())
    tmp.replace(target)
    checksum = sha256(target.read_bytes()).hexdigest()
    (output / "SHA256SUMS").write_text(f"{checksum}  {target.name}\n", encoding="ascii")
    print(f"{target.name}  {target.stat().st_size:,} bytes  SHA-256 {checksum}")


if __name__ == "__main__":
    main()
