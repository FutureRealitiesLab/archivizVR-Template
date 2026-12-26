# Learnings

Was wir beim Bauen von ArchViz VR (Haus D29) herausgefunden haben. Neue Erkenntnisse hier ergänzen:
kurz, mit Ursache und Lösung.

Stand: 26.12.2026, Godot 4.7.2, Pico 4 Ultra Enterprise, OpenXR Vendors 5.1.0.

## Pico und Rendering

- **Mobile Renderer.** SDFGI, SSAO und SSR gibt es dort nicht; das Licht ist in die Texturen gebacken.
  Lampen und Sonne in den Szenen sind deshalb ausgeblendet.
- **Foveation:** `vrs_mode = VRS_XR`, Level 2. Eye Tracking aus (kann die Pico-Laufzeit abstürzen lassen).
  Glow aus, Nachbearbeitung schaltet Foveation ab.
- **Meta Quest** ist zurückgestellt. Der letzte Stand dafür ist Commit `1ad4b90`.

## Standby und Ladebildschirm

- **Symptom:** Nach Standby oder beim ersten Start nur der Ladebildschirm, nach Neustart der App geht es.
- **Ursache:** `session_stopping` wechselte in den Desktop-Modus (`use_xr = false`). Von dort führte nichts zurück.
- **Lösung:** XR eingeschaltet lassen, die Laufzeit startet die Session selbst wieder. Auf der Brille bestätigt.

## Texturen

- **Klötzchen auf glatten Wänden** kommen von der Kompression (ETC2 auf der Brille), nicht vom Bake.
- **Lösung:** `compress/high_quality=true` (ASTC 4x4). Steht in den Importvorgaben (`project.godot`,
  `[importer_defaults]`) und in den vorhandenen `.import`-Dateien. Preis: APK rund 410 statt 250 MB.
- **`.import`-Dateien behalten,** wenn neue Modelle kopiert werden: Dateien überschreiben, Ordner nicht löschen.
- **Gebackene Textur auf UV2:** Godot liest die Textur immer mit dem ersten UV-Satz, auch wenn das glTF
  `texCoord 1` sagt. Folge war ein Flickenmuster auf Wänden, Fassade und Fensterrahmen.
  `scripts/bake_uv2.gd` setzt für Materialien `Baked_*` mit zweitem UV-Satz einen eigenen Shader.
  Sauberer wäre, in Blender die Bake-UV als ersten Satz zu exportieren.

## Bewegliche Teile

Alles wird beim Start aus Namen und Geometrie erkannt, nichts ist in der Szene verdrahtet.
Deshalb überlebt es neue Bakes, solange diese Namen bleiben:

| Teil | Namen aus Blender | Voraussetzung |
|---|---|---|
| Fensterflügel | `<Fenster>_Flügel_<Feld>`, `<Fenster>_Rahmen` | Ursprung am Band, Griffmaterial `D29_Griff*` |
| Zimmertür | `<Geschoss>_Tür_NN_Blatt[_A/_B]`, `..._Griff[_A/_B]` | Ursprung am Band, geschlossen exportiert |
| Haustür | `_HT_..Door..` | ein Mesh; Zarge ist das größte Teil, Griffe ragen über das Blatt hinaus |
| Raffstores | `raffstores.json` im Exportordner | wird mit den Modellen kopiert |

- Bei den Türblättern liegt die Breite nicht auf derselben lokalen Achse wie bei den Fensterflügeln.
  Die Achse immer aus der Geometrie ableiten.
- Fenster und Türen öffnen in VR nur mit Grip (Trigger gehört den Raffstores), jeder Flügel für sich.
  Flügel ohne Griff werden an der freien Kante gefasst, neben einem geschlossenen Nachbarn erst,
  wenn der offen ist.
- Fensterflügel stoppen dort, wo sie im Kollisionsmodell an Laibung oder Wand stoßen (einmalig je
  Flügel abgetastet, höchstens 180 Grad). Möbel und andere Flügel zählen nicht.
- Eine Aufschlagrichtung steht nicht im Modell. Mit Grip bestimmt die Hand die Richtung, am Desktop
  gehen Türen von der Person weg auf. Die Haustür geht immer nach beiden Seiten.
- Haustür umbauen oder mit dem Glasfeld tauschen ist unkritisch, auch gespiegelt: Die Bandseite liegt
  gegenüber vom Griff. Bedingung: Name `_HT_..Door..`, ein Mesh mit Zarge und Blatt, Glasfeld als eigenes
  Objekt. Tür und Glas haben keine Kollision.
- Die Kollision (`kollider.glb`) enthält keine Türen: Durch geschlossene Türen kann man laufen.
- Offen: die zwei Schiebetüren im EG.

## Physik

- `physics/3d/run_on_separate_thread=true`: Abfragen wie `direct_space_state` gehen nur in
  `_physics_process`. Außerhalb kommt `null` zurück, auch in Testskripten.

## Blender

- Baken über `Bake.bat`, Kollision getrennt über `Collider.bat` (bei Änderungen an der Architektur beide).
- Übergabe zwischen Blender und Godot: `UEBERGABE.md` im Blender-Ordner.

## APK exportieren

```powershell
& "$env:USERPROFILE\Desktop\Godot_v4.7.2-stable_win64.exe" --path . --export-debug "Pico 4 Ultra Enterprise" "ArchViz VR Pico.apk"
```

- **Nicht mit `--headless` exportieren:** Dann werden keine Shader vorgebacken.
- **Editor vorher schließen.** Er hält die DLL des Vendor-Plugins fest, das Plugin lädt beim zweiten
  Prozess nicht. Alternative: aus einer Kopie des Projekts exportieren.
- Die Fehler zu `demo_room.tscn` sind bekannt: Die Szene ist kaputt und in der Szenenliste abgeschaltet.

## Installieren und Log lesen

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r "ArchViz VR Pico.apk"
```

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" shell run-as com.archviz.vr cat files/logs/godot.log
```

- Die Log-Datei ist in `project.godot` eingeschaltet (`[debug]`), ältere Starts liegen daneben.
- Systemmeldungen stehen nur im Logcat (`adb logcat -d`); der ist nach einem Neustart der Brille leer.
