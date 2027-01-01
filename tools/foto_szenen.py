"""Das gebackene Haus aus dem Blender-Ordner übernehmen.

Aufruf im Projektordner, sobald der Bake fertig ist:
    python tools/foto_szenen.py "<Blender-Ordner>"
Kopiert den Export-Ordner samt Kollider (ohne People) und setzt in a24_foto.tscn die
Absturzsicherung am Ankleidefenster. Danach in Godot importieren.
"""
import json
import pathlib
import re
import shutil
import sys

PROJEKT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = PROJEKT / "assets"
SZENEN = PROJEKT / "scenes" / "environment"
# Entwurf A24-261229 (Falttüren im OG), auf Wunsch die einzige Variante, obwohl er im Blender-Ordner
# inzwischen im Archiv liegt. Frühere Stände stehen in der Git-Historie.
MODELLE = "archiv/varianten/export_foto_261229"
KOLLIDER = "archiv/varianten/export_collider_261229"


def lese(pfad):
    return pfad.read_text(encoding="utf-8").replace("\r\n", "\n")


def schreibe(pfad, text):
    pfad.write_text(text, encoding="utf-8", newline="\n")


def import_vorlage(vorlage, ziel, quelle_res):
    """.import mit den Einstellungen der Vorlage; uid und Cache-Pfade vergibt Godot neu."""
    if ziel.exists() or not vorlage.exists():
        return
    text = re.sub(r"^(uid|path|dest_files)=.*\n", "", lese(vorlage), flags=re.M)
    text = re.sub(r"^source_file=.*$", f'source_file="{quelle_res}"', text, flags=re.M)
    schreibe(ziel, text)


def kopiere_modelle(quelle, ordner):
    ziel = ASSETS / ordner
    ziel.mkdir(exist_ok=True)
    # ohne People; ohne .import, Blender setzt dort die niedrige Kompressionsqualität
    dateien = [d for d in quelle.iterdir()
               if d.is_file() and d.name != "desktop.ini" and d.suffix != ".import" and "_People" not in d.name]
    namen = {d.name for d in dateien}
    for datei in dateien:
        shutil.copy2(datei, ziel / datei.name)
    for alt in ziel.iterdir():
        if alt.name.removesuffix(".import") not in namen:
            alt.unlink()
    for datei in dateien:
        if datei.suffix == ".gltf":
            # neue Modelle bekommen die Import-Einstellungen von EG.gltf
            import_vorlage(ziel / "EG.gltf.import", ziel / (datei.name + ".import"),
                           f"res://assets/{ordner}/{datei.name}")


def absturzsicherung(text, modelle):
    """Ankleidefenster (OG West_02) bodentief, aber ohne sichtbare Absturzsicherung im Export:
    die des Nachbarfensters ein zweites Mal setzen, auf 0,62 m halbiert. Maße aus dem Blender-Stand
    A24-261229; entfällt, sobald der Export eine eigene mitbringt."""
    option = modelle / "Option_Sturzsicherung.gltf"
    fenster = json.loads(lese(modelle / "OG_Fenster.gltf"))
    if not option.exists() or "West_02_Sturzsicherung" in lese(option):
        return text
    for knoten in fenster["nodes"]:
        if knoten.get("name", "").startswith("OG_Fenster_West_02_Flügel"):
            teile = fenster["meshes"][knoten["mesh"]]["primitives"]
            if max(fenster["accessors"][t["attributes"]["POSITION"]]["max"][1] for t in teile) < 1.8:
                return text     # festes Unterlicht, keine Sicherung nötig
    if 'name="Sturzsicherung_Ankleide"' in text:
        return text
    muster = re.search(r'\[node name="Option_Sturzsicherung" parent="Modell" instance=ExtResource\("([^"]+)"\)\]\n', text)
    zusatz = (f'[node name="Sturzsicherung_Ankleide" parent="Modell" instance=ExtResource("{muster[1]}")]\n'
              "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 0.5, 0, 0, -3.585)\n\n")
    return text[:muster.start()] + zusatz + text[muster.start():]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    blender = pathlib.Path(sys.argv[1])
    kopiere_modelle(blender / MODELLE, "Exportfoto")
    shutil.copy2(blender / KOLLIDER / "kollider.glb", ASSETS / "kollision" / "kollider.glb")

    szene = SZENEN / "a24_foto.tscn"
    text = absturzsicherung(lese(szene), ASSETS / "Exportfoto")
    fehlt = [p for p in re.findall(r'path="res://(assets/[^"]+)"', text) if not (PROJEKT / p).exists()]
    if fehlt:
        sys.exit("Fehlt (Bake fertig?): " + ", ".join(fehlt))
    schreibe(szene, text)
    print("Modelle kopiert")

if __name__ == "__main__":
    main()
