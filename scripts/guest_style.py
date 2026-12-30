#!/usr/bin/env python3
"""Copia l'aspetto comune (shared/guest-style/system.html) nelle pagine che si aprono sui telefoni.

Ogni pagina deve bastare a se stessa, perché la TV la serve da sola: per questo il blocco è copiato
e non collegato. Uso: `python3 scripts/guest_style.py`, oppure con `--check` per controllare soltanto.
La parete (wall.html) resta fuori: è lo schermo grande della festa, non un telefono.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAGES = [ROOT / "shared/assets/guest" / (name + ".html") for name in ("index", "calendar", "google", "book", "recap", "souvenir", "door")]
PAGES.append(ROOT / "site/google/index.html")
BLOCK = re.compile(r"<!-- sistema: inizio.*?<!-- sistema: fine -->\n", re.S)


def main() -> int:
    block = (ROOT / "shared/guest-style/system.html").read_text(encoding="utf-8")
    if not BLOCK.fullmatch(block):
        sys.exit("system.html: mancano i segni di inizio e fine")
    old = []
    for page in PAGES:
        text = page.read_text(encoding="utf-8")
        new, count = BLOCK.subn(lambda _: block, text)
        if count != 1:
            sys.exit(f"{page.relative_to(ROOT)}: trovati {count} blocchi, ne serve uno")
        if new != text:
            old.append(str(page.relative_to(ROOT)))
            if "--check" not in sys.argv:
                page.write_text(new, encoding="utf-8")
    if "--check" in sys.argv and old:
        sys.exit("Da aggiornare con scripts/guest_style.py: " + ", ".join(old))
    print("Pagine uguali al modello" if not old else "Aggiornate: " + ", ".join(old))
    return 0


if __name__ == "__main__":
    sys.exit(main())
