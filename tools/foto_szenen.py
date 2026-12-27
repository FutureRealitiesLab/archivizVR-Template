"""Set 2 (Fotorealismus) übernehmen und die Szenen a24_foto und a24_foto_people erzeugen.

Aufruf im Projektordner, sobald der Foto-Bake fertig ist:
    python tools/foto_szenen.py "<Blender-Ordner>"
Kopiert export_foto nach assets/Exportfoto, leitet die Szenen aus a24 ab (also nach Änderungen
an a24 erneut laufen lassen) und trägt sie in die Szenenliste ein. Danach in Godot importieren.

Zum Prüfen ohne fertigen Bake: --probe schreibt die Szenen mit den jetzigen Modellen
als _probe_*.tscn und ändert sonst nichts.
"""
import math
import pathlib
import re
import shutil
import sys

PROJEKT = pathlib.Path(__file__).resolve().parent.parent
SZENEN = PROJEKT / "scenes" / "environment"
SONNE = (0.372, 0.669, 0.644)     # Richtung zur Sonne, aus UEBERGABE_27-12.md
HIMMEL = "res://assets/foto/d29_himmel_2k.hdr"


def lese(pfad):
    return pfad.read_text(encoding="utf-8").replace("\r\n", "\n")


def schreibe(pfad, text):
    pfad.write_text(text, encoding="utf-8", newline="\n")


def ersetze(text, muster, neu):
    text, anzahl = re.subn(muster, lambda _: neu, text, count=1, flags=re.S)
    if anzahl != 1:
        sys.exit("Stelle in a24.tscn nicht gefunden: " + muster)
    return text


def sonnenlicht():
    """Transform3D-Zeile eines Lichts, dessen -Z von der Sonne weg zeigt."""
    def norm(v):
        laenge = math.sqrt(sum(a * a for a in v))
        return [a / laenge for a in v]

    def kreuz(a, b):
        return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]

    z = norm(SONNE)
    x = norm(kreuz([0, 1, 0], z))
    y = kreuz(z, x)
    zeilen = [f"{achse[i]:.6f}" for i in range(3) for achse in (x, y, z)]
    return "transform = Transform3D(%s, 0, 8, 0)" % ", ".join(zeilen)


def foto_a24(text, ordner):
    text = re.sub(r'^(\[gd_scene format=3) uid="[^"]*"', r"\1", text)
    if ordner != "Exportordner":
        text = re.sub(r'uid="[^"]*" (path="res://assets/)Exportordner/', r"\1Exportordner/", text)
        text = text.replace("res://assets/Exportordner/", f"res://assets/{ordner}/")
    text = ersetze(text, r'\[sub_resource type="ProceduralSkyMaterial".*?\n\n',
                   '[sub_resource type="PanoramaSkyMaterial" id="ProceduralSkyMaterial_1"]\n'
                   'panorama = ExtResource("foto_himmel")\n\n')
    text = ersetze(text, r"\[ext_resource ",
                   f'[ext_resource type="Texture2D" path="{HIMMEL}" id="foto_himmel"]\n[ext_resource ')
    # AgX und Belichtung stecken schon im Bake, sonst wirkt es doppelt
    text = ersetze(text, r"tonemap_mode = 2\ntonemap_white = 6\.0\n", "tonemap_mode = 0\n")
    text = ersetze(text, r'(?<=type="DirectionalLight3D" parent="\." unique_id=1080872424\]\n)'
                         r"transform = [^\n]*\nvisible = false\n",
                   sonnenlicht() + "\n")
    return text


def foto_people(text, ordner, haus):
    text = re.sub(r'^(\[gd_scene format=3) uid="[^"]*"', r"\1", text)
    text = text.replace("res://scenes/environment/a24.tscn", haus)
    return text.replace("res://assets/Exportordner/", f"res://assets/{ordner}/")


def fehlende(text, ordner):
    pfade = re.findall(r'path="res://assets/%s/([^"]+)"' % ordner, text)
    return [p for p in pfade if not (PROJEKT / "assets" / ordner / p).exists()]


def main():
    probe = "--probe" in sys.argv
    ordner = "Exportordner" if probe else "Exportfoto"
    vor = "_probe_" if probe else ""
    haus = f"res://scenes/environment/{vor}a24_foto.tscn"

    if not probe:
        if len(sys.argv) < 2:
            sys.exit(__doc__)
        quelle = pathlib.Path(sys.argv[1]) / "export_foto"
        ziel = PROJEKT / "assets" / ordner
        ziel.mkdir(exist_ok=True)
        for datei in quelle.iterdir():
            # Texturen ohne .import: Blender setzt dort die niedrige Kompressionsqualität
            neu_import = datei.name.endswith(".gltf.import") and not (ziel / datei.name).exists()
            if datei.is_file() and datei.name != "desktop.ini" and (datei.suffix != ".import" or neu_import):
                shutil.copy2(datei, ziel / datei.name)

    haus_text = foto_a24(lese(SZENEN / "a24.tscn"), ordner)
    people_text = foto_people(lese(SZENEN / "a24_people.tscn"), ordner, haus)
    fehlt = fehlende(haus_text, ordner) + fehlende(people_text, ordner)
    if fehlt:
        sys.exit("Fehlt in export_foto (Bake fertig?): " + ", ".join(fehlt))
    schreibe(SZENEN / f"{vor}a24_foto.tscn", haus_text)
    schreibe(SZENEN / f"{vor}a24_foto_people.tscn", people_text)

    if not probe:
        liste = PROJEKT / "scenes" / "scene_list.tres"
        text = lese(liste)
        if "a24_foto.tscn" not in text:
            nach = '"res://scenes/environment/a24_people.tscn", '
            text = text.replace(nach, nach + f'"{haus}", "res://scenes/environment/a24_foto_people.tscn", ', 1)
            schreibe(liste, text)
    print("Szenen geschrieben:", vor + "a24_foto, " + vor + "a24_foto_people")


if __name__ == "__main__":
    main()
