"""Beide Haus-Varianten aus dem Blender-Ordner übernehmen.

Aufruf im Projektordner, sobald die Bakes fertig sind:
    python tools/foto_szenen.py "<Blender-Ordner>"
Kopiert die Export-Ordner aus VARIANTEN samt Kollidern (ohne People) und schreibt
a24_foto_variante.tscn neu aus a24_foto.tscn. a24_foto.tscn ist die Hauptszene: dort
ändern, danach dieses Skript erneut laufen lassen. Danach in Godot importieren.
"""
import json
import pathlib
import re
import shutil
import sys

PROJEKT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = PROJEKT / "assets"
SZENEN = PROJEKT / "scenes" / "environment"
# (Modellordner im Blender-Ordner, Ziel unter assets, Kolliderordner, Kollider im Projekt)
VARIANTEN = [
    ("export_foto", "Exportfoto", "export_collider", "kollider.glb"),
    # Test-Variante: seit 30.12. der Entwurf A24-261229 (Falttüren im OG)
    ("export_foto_261229", "Exportfoto_variante", "export_collider_261229", "kollider_variante.glb"),
]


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
            name = datei.name + ".import"
            vorlage = ASSETS / "Exportfoto" / name
            if not vorlage.exists():
                vorlage = ASSETS / "Exportfoto" / "EG.gltf.import"
            import_vorlage(vorlage, ziel / name, f"res://assets/{ordner}/{datei.name}")


def variante(text):
    """Szene der Variante aus der Hauptszene: andere Modelle und anderer Kollider."""
    text = re.sub(r'^(\[gd_scene format=3) uid="[^"]*"', r"\1", text)
    text = re.sub(r'uid="[^"]*" (path="res://assets/(?:Exportfoto/|kollision/kollider\.glb))', r"\1", text)
    text = text.replace("res://assets/Exportfoto/", "res://assets/Exportfoto_variante/")
    return text.replace("res://assets/kollision/kollider.glb", "res://assets/kollision/kollider_variante.glb")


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
    muster = re.search(r'\[node name="Option_Sturzsicherung" parent="Modell" instance=ExtResource\("([^"]+)"\)\]\n', text)
    zusatz = (f'[node name="Sturzsicherung_Ankleide" parent="Modell" instance=ExtResource("{muster[1]}")]\n'
              "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 0.5, 0, 0, -3.585)\n\n")
    return text[:muster.start()] + zusatz + text[muster.start():]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    blender = pathlib.Path(sys.argv[1])
    for modelle, ordner, kollider, kollider_name in VARIANTEN:
        kopiere_modelle(blender / modelle, ordner)
        shutil.copy2(blender / kollider / "kollider.glb", ASSETS / "kollision" / kollider_name)
    import_vorlage(ASSETS / "kollision" / "kollider.glb.import", ASSETS / "kollision" / "kollider_variante.glb.import",
                   "res://assets/kollision/kollider_variante.glb")

    text = variante(lese(SZENEN / "a24_foto.tscn"))
    text = absturzsicherung(text, ASSETS / VARIANTEN[1][1])
    fehlt = [p for p in re.findall(r'path="res://(assets/[^"]+)"', text) if not (PROJEKT / p).exists()]
    if fehlt:
        sys.exit("Fehlt (Bake fertig?): " + ", ".join(fehlt))
    schreibe(SZENEN / "a24_foto_variante.tscn", text)
    print("Modelle kopiert, a24_foto_variante.tscn geschrieben")


if __name__ == "__main__":
    main()
