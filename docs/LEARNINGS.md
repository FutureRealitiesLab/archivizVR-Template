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

## Licht und Dunkelheit zur Laufzeit (Grusel-Edition, `grusel/`)

- Das Licht steckt in den Texturen, die Materialien sind unbeleuchtet: Lampen und `SpotLight3D`
  bewirken nichts. Dunkelheit und Taschenlampe rechnet ein eigener Shader (`grusel/nacht.gd`),
  der die vorhandene Textur weiterverwendet (kein zweiter Texturensatz).
- Beim Tauschen beide Materialarten beachten: normale (UV1) und `bake_uv2.gdshader` (Atlas auf
  UV2). `material_override` geht den Flächenmaterialien vor, Lamellen sind ein `MultiMesh`.
- Ein paar Materialien sind doch beleuchtet (z. B. Wärmepumpe). Sie brauchen im Nacht-Shader eine
  beleuchtete Variante, sonst werden die Flächen beim Umschalten sichtbar flach. Bei `hell = 1`
  ist der Tausch dann kaum zu sehen, deshalb kann die Dämmerung weich beginnen.
- Physikabfragen (`direct_space_state`) nur aus `_physics_process` heraus, sonst `null`.

## Wege durchs Haus (Zombie-Modus, `zombie/`)

- Ein Navigationsnetz lässt sich zur Laufzeit aus `assets/kollision/kollider.glb` berechnen
  (etwa 25 ms am PC, 400 Polygone). Es verbindet UG, EG und OG, die Hochbett-Galerie nicht.
- Türen und Möbel fehlen in der Kollision: Wege führen durch Türöffnungen und durch Möbel.
- Figuren auf Wegpunkten nur waagrecht messen und die Höhe per Strahl vom Boden holen, sonst
  bleiben sie an Treppen und Wegpunkten hängen.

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
  Das Skript ist `@tool`, sonst zeigt der Editor das Flickenmuster; vor dem Speichern nimmt es seine
  Materialien wieder weg.
  Sauberer wäre, in `bake.py` die Bake-UV auf den gebackenen Flächen in den ersten Satz zu schreiben.

## Bewegliche Teile

Alles wird beim Start aus Namen und Geometrie erkannt, nichts ist in der Szene verdrahtet.
Deshalb überlebt es neue Bakes, solange diese Namen bleiben:

| Teil | Namen aus Blender | Voraussetzung |
|---|---|---|
| Fensterflügel | `<Fenster>_Flügel_<Feld>`, `<Fenster>_Rahmen` | Ursprung am Band, Griffmaterial `D29_Griff*` |
| Zimmertür | `<Geschoss>_Tür_NN_Blatt[_A/_B]`, `..._Griff[_A/_B]` | Ursprung am Band, geschlossen exportiert |
| Haustür | `EG_Haustuer_Flügel_N`, `EG_Haustuer_Rahmen` | wie ein Fensterflügel, nur nach innen |
| Raffstores | `raffstores.json` im Modellordner | wird mit den Modellen kopiert |
| Falttür | `<Geschoss>_Falttür_NN_Blatt_A/_B`, `..._Griff` | Ursprung A an der Zarge, B am Band zwischen den Blättern, geschlossen |

- Falttür: Die Faltseite liest Godot aus Blatt A (weg von seiner Dicke). Der Griff sitzt nahe der
  Laufschiene und bewegt sich fast nur entlang der Wand, deshalb zählt beim Ziehen beides: Weg zur
  Zarge und zur Faltseite.

- Bei den Türblättern liegt die Breite nicht auf derselben lokalen Achse wie bei den Fensterflügeln.
  Die Achse immer aus der Geometrie ableiten.
- Fenster und Türen öffnen in VR nur mit Grip (Trigger gehört den Raffstores), jeder Flügel für sich.
  Flügel ohne Griff werden an der freien Kante gefasst, neben einem geschlossenen Nachbarn erst,
  wenn der offen ist.
- Fensterflügel stoppen dort, wo sie im Kollisionsmodell an Laibung oder Wand stoßen (einmalig je
  Flügel abgetastet, höchstens 180 Grad). Möbel, andere Flügel und die Absturzsicherung (`K_Absturz*`)
  zählen nicht.
- Eine Aufschlagrichtung steht nicht im Modell. Mit Grip bestimmt die Hand die Richtung, am Desktop
  gehen Türen von der Person weg auf.
- Die Kollision (`kollider.glb`) enthält keine Türen: Durch geschlossene Türen kann man laufen.
- Einfacher Modus: Türen und Haustür gehen beim Gehen 1 m voraus auf (`drehfenster.gd`, `schiebe_auf`)
  und bleiben offen. Schiebetüren nicht.
- Griffe von Fenstern und Haustür sind über ihre ganze Ausdehnung greifbar, je Blattseite ein Kasten.
- Offen: die zwei Schiebetüren im EG.

## Handy-Viewer

- Stream (Casting) geht bei Pico nicht aufs iPhone. Deshalb schickt die App nur die Kameralage
  (`scripts/viewer_server.gd`, HTTP + Server-Sent Events), das Handy rendert selbst (`viewer/index.html`, WebGL2 ohne Bibliotheken).
- `tools/viewer_modell.gd` erzeugt `viewer/haus.dat` und `viewer/haus_variante.dat` aus den beiden a24-Szenen
  (Texturen 512 px, je ca. 19 MB). Liegen nicht in git; nach neuem Bake neu erzeugen. Ins APK kommt `viewer/`
  über `include_filter` im Pico-Preset.
- Das Handy merkt sich die Modelle in IndexedDB (geht über http, der Cache-Speicher nur über https) und lädt nur
  bei neuer Prüfsumme. Die App schickt Modellname und MD5 mit der Position.
- Bewegliches: Flügel, Türen und Schiebetüren sind im Viewer-Modell eigene Teile unter dem Namen ihres Blatts,
  die App schickt deren Bewegung gegenüber dem Export. Raffstores zeichnet das Handy selbst aus
  `raffstores.json` und dem Stand. Neue bewegliche Bauteile brauchen beides (`drehfenster.gd` `viewer_stand`,
  `viewer_modell.gd` `_knoten`).
- `-s`-Skripte kennen beim Laden keine Autoloads: Meldungen dazu beim Erzeugen sind harmlos, Werte aus
  solchen Skripten aber nicht lesbar.
- Braucht `permissions/internet=true`. Jeder im selben WLAN kann zusehen und die Modi schalten (`POST /modus/sc|zo/0|1`
  mit Kopf `X-ArchViz`, damit fremde Webseiten nicht schalten können). Gäste-WLANs sperren oft Gerät zu Gerät.
- Grusel- und Zombie-Effekte werden nicht übertragen.

## Controller

- VR startet im einfachen Modus (`XRManager.einfach`): nur Trigger = vorwärts. A rechts 1 s halten
  schaltet um; A kurz (nächste Szene) löst deshalb erst beim Loslassen aus.
- `assets/controller/`: `pico-4u` aus den WebXR Input Profiles (MIT, Lizenz liegt daneben), Ursprung
  passt zur OpenXR-Pose `grip`. Tasten sind Knoten `<name>_value` mit Endlagen `_min`/`_max`.
- Beschriftungen stehen in `scripts/controller_modell.gd`; bei neuer Tastenbelegung dort anpassen.
- Ungeprüft: OpenXR Render Models (Modelle direkt von der Brille).

## Physik

- VR hat Schwerkraft per Strahl unter der Brille. Höhensprünge über 80 cm (`floor_max_sprung`)
  werden ignoriert, damit Hinauslehnen nicht zum Absturz führt. Hinunter geht es über Treppen,
  Rampen oder mit den Flugtasten.

- `physics/3d/run_on_separate_thread=true`: Abfragen wie `direct_space_state` gehen nur in
  `_physics_process`. Außerhalb kommt `null` zurück, auch in Testskripten.

## Blender

- Baken über `Bake.bat`, Kollision getrennt über `Collider.bat` (bei Änderungen an der Architektur beide).
- Übergabe zwischen Blender und Godot: `UEBERGABE.md` im Blender-Ordner.

## Zwei Varianten (Foto-Bakes)

- Hauptvariante: `export_foto`. Test-Variante: seit 30.12. `export_foto_261229` (Falttüren); die
  Haustür-Variante `export_foto_variante` ist verworfen. Welche Ordner gelten, steht in
  `tools/foto_szenen.py` (`VARIANTEN`). Kollider und Atlanten nicht mischen.
- Sobald die Bakes fertig sind: `python tools/foto_szenen.py "<Blender-Ordner>"`, dann in Godot importieren.
- `a24_foto.tscn` ist die Hauptszene (Sonden, Himmel, Sonne). `a24_foto_variante.tscn` wird daraus
  erzeugt und nicht von Hand geändert.
- `.import`-Dateien nie aus Blender kopieren. Neue Ordner bekommen die Einstellungen der Hauptvariante.
- Ein in Blender offen exportierter Flügel steht auch in Godot offen (erster Griff oder Klick schließt).
- Noch ungetestet: Ausrichtung des Himmels (helle Seite nach Südsüdost) und die Wirkung der Sonne
  auf die PBR-Teile.
- `Option_Sturzsicherung` liegt sichtbar unter `Modell` (ohne Kollision).
- Sie deckt nur `OG_Fenster_West_01`. Ist das Ankleidefenster `West_02` bodentief (Variante A24-261229), setzt
  `tools/foto_szenen.py` sie dort ein zweites Mal, halb so breit. Entfällt, sobald der Export eine eigene hat.

## APK exportieren

```powershell
& "$env:USERPROFILE\Desktop\Godot_v4.7.2-stable_win64.exe" --path . --export-debug "Pico 4 Ultra Enterprise" "ArchViz VR Pico.apk"
```

- **Nicht mit `--headless` exportieren:** Dann werden keine Shader vorgebacken.
- **Editor vorher schließen.** Er hält die DLL des Vendor-Plugins fest, das Plugin lädt beim zweiten
  Prozess nicht. Alternative: aus einer Kopie des Projekts exportieren.
- Die Modelle werden in Blender mit `bake_foto2.py` gebacken (`bake.py` allein lässt die EG-Decke schwarz),
  Import mit `tools/foto_szenen.py`.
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
