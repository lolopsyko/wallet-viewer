#!/usr/bin/env python3
"""Génère index.html : une galerie légère des cartes Apple Wallet du dossier Passes/Cards."""
import json
import re
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).parent
CARDS = ROOT / "Passes" / "Cards"
STYLES = ["boardingPass", "coupon", "eventTicket", "generic", "storeCard"]
FIELD_GROUPS = ["headerFields", "primaryFields", "secondaryFields", "auxiliaryFields", "backFields"]
LANGS = ["fr", "en"]


def read_strings(path):
    raw = path.read_bytes()
    for enc in ("utf-16", "utf-8-sig"):
        try:
            text = raw.decode(enc)
            if '"' in text:
                break
        except UnicodeDecodeError:
            continue
    else:
        return {}
    return {k: v for k, v in re.findall(r'"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text)}


def find_image(folder, name):
    for lang in LANGS:
        for suffix in ("@2x", "@3x", ""):
            p = folder / f"{lang}.lproj" / f"{name}{suffix}.png"
            if p.exists():
                return p
    for suffix in ("@2x", "@3x", ""):
        p = folder / f"{name}{suffix}.png"
        if p.exists():
            return p
    return None


def url(p):
    return quote(p.relative_to(ROOT).as_posix())


def load(folder):
    d = json.loads((folder / "pass.json").read_text(encoding="utf-8"))
    strings = {}
    for lang in reversed(LANGS):
        f = folder / f"{lang}.lproj" / "pass.strings"
        if f.exists():
            strings.update(read_strings(f))
    tr = lambda v: strings.get(v, v) if isinstance(v, str) else v

    style = next((s for s in STYLES if s in d), "generic")
    body = d.get(style, {})
    fields = {
        g: [{"label": tr(f.get("label", "")), "value": tr(f.get("value", ""))} for f in body.get(g, [])]
        for g in FIELD_GROUPS
    }
    barcode = d.get("barcode") or (d.get("barcodes") or [None])[0]
    images = {n: find_image(folder, n) for n in ("logo", "icon", "strip", "background", "thumbnail", "footer")}
    return {
        "id": folder.name,
        "style": style,
        "transit": body.get("transitType"),
        "org": tr(d.get("organizationName", "")),
        "desc": tr(d.get("description", "")),
        "logoText": tr(d.get("logoText", "")),
        "date": d.get("relevantDate") or d.get("expirationDate") or "",
        "voided": bool(d.get("voided")),
        "fg": d.get("foregroundColor"),
        "bg": d.get("backgroundColor"),
        "label": d.get("labelColor"),
        "fields": fields,
        "barcode": {"format": barcode.get("format"), "message": barcode.get("message"),
                    "alt": barcode.get("altText")} if barcode else None,
        "img": {k: url(v) for k, v in images.items() if v},
    }


def main():
    passes = []
    for folder in sorted(CARDS.glob("*.pkpass")):
        try:
            passes.append(load(folder))
        except Exception as e:
            print(f"ignoré {folder.name}: {e}")
    template = (ROOT / "template.html").read_text(encoding="utf-8")
    data = json.dumps(passes, ensure_ascii=False).replace("</", "<\\/")
    (ROOT / "index.html").write_text(template.replace("__DATA__", data), encoding="utf-8")
    print(f"{len(passes)} cartes -> index.html")


if __name__ == "__main__":
    main()
