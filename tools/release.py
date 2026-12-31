"""Check and build the package. python -I tools/release.py [--check]   Result: dist/GoblinDash-<version>.zip"""
import re, sys, zipfile
from pathlib import Path

A = Path("GoblinDash")
KINDS = {".lua", ".toc", ".tga", ".ogg", ".ttf", ".txt"}
bad = []
toc = (A / "GoblinDash.toc").read_text(encoding="utf-8")
version = re.search(r"^## Version: (\S+)", toc, re.M)[1]
core = re.search(r'ns\.VERSION = "([^"]+)"', (A / "Core.lua").read_text(encoding="utf-8"))[1]
if version != core:
    bad.append(f"Versions differ: .toc {version}, Core.lua {core}")
files = sorted(f for f in A.rglob("*") if f.is_file())
listed = {l.strip().replace("\\", "/") for l in toc.splitlines() if l.strip() and not l.startswith("#")}
lua = {f.relative_to(A).as_posix() for f in files if f.suffix == ".lua"}
if listed != lua:
    bad.append(f".toc and files do not match: {sorted(listed ^ lua)}")
for f in files:
    if f.suffix not in KINDS:
        bad.append(f"Unexpected file: {f}")
    if f.suffix in {".lua", ".toc"} and f.read_bytes().startswith(b"\xef\xbb\xbf"):
        bad.append(f"BOM at the start: {f}")
# Every image in the atlas must exist, every file must be used
code = "\n".join(f.read_text(encoding="utf-8") for f in files if f.suffix == ".lua")
skins = {p + s for p in re.findall(r'prefix = "(\w+_)"', code) for s in ("run", "jump", "duck", "hit")}
atlas = set(re.findall(r"^\t(\w+) = \{ file", code, re.M))
if skins - atlas:
    bad.append(f"Character without images: {sorted(skins - atlas)}")
art = set(re.findall(r'file = "(\w+)"', code)) | set(re.findall(r"Art\\+(\w+)", code + toc))
have = {f.stem for f in (A / "Art").glob("*.tga")}
if art - have:
    bad.append(f"Image missing: {sorted(art - have)}")
if have - art:
    bad.append(f"Image unused: {sorted(have - art)}")
if bad:
    sys.exit("\n".join(bad))
if "--check" in sys.argv:
    print(f"Package is fine: {version}, {len(files)} files")
    sys.exit()
Path("dist").mkdir(exist_ok=True)
out = Path(f"dist/GoblinDash-{version}.zip")
entries = [(f.as_posix(), f.read_bytes()) for f in files] + [("GoblinDash/LICENSE.txt", Path("LICENSE").read_bytes())]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for name, data in entries:
        info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))  # fixed timestamp: same content, same package
        info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(info, data)
with zipfile.ZipFile(out) as z:
    assert z.testzip() is None
print(out, len(entries), "files,", out.stat().st_size // 1024, "KB")
