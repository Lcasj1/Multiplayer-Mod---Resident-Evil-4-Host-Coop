"""Makes the zip that players extract into the game folder.

usage: python make_zip.py re4_coop_2p.dll dinput8.dll out.zip

The scripts go in the zip as they are in ../scripts.
"""
import hashlib, os, sys, zipfile

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
plugin, reframework, out = sys.argv[1:4]
read = lambda *p: open(os.path.join(*p), "rb").read()
text = lambda b: b"\xef\xbb\xbf" + b.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")

files = {
    "dinput8.dll": read(reframework),
    "modinfo.ini": read(here, "modinfo.ini").replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"),
    "RE4Coop-README.txt": text(read(here, "README.txt")),
    "RE4Coop-LEIA-ME.txt": text(read(here, "LEIA-ME.txt")),
    "reframework/plugins/re4_coop_2p.dll": read(plugin),
}
scripts = os.path.join(root, "scripts")
for name in sorted(os.listdir(scripts)):
    data = read(scripts, name)
    files["reframework/autorun/" + name] = data
notice = files["reframework/autorun/coop_aleatorio.lua"].decode("utf-8")
notice = " ".join(l[2:].strip() for l in notice[notice.index("-- MIT License."):notice.index("local VERSAO")].splitlines())
licenses = [
    ("REFramework (dinput8.dll, not modified; its plugin header API.h is used by re4_coop_2p.dll)\nhttps://github.com/praydog/REFramework",
     read(root, "plugin", "third_party", "reframework", "LICENSE.txt").decode("utf-8")),
    ("BioRand for RE4R (enemy spawn table in coop_aleatorio.lua)\nhttps://github.com/biorand/re4r", notice),
]
files["RE4Coop-LICENSES.txt"] = text(("\n\n" + "=" * 100 + "\n\n").join(a + "\n\n" + b.strip() for a, b in licenses).encode("utf-8") + b"\n")

with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for name in sorted(files, key=lambda n: (n.count("/"), n)):
        info = zipfile.ZipInfo(name, (2026, 12, 27, 0, 0, 0))
        info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(info, files[name])
print(len(files), "files", os.path.getsize(out), "bytes", hashlib.sha256(read(out)).hexdigest())
