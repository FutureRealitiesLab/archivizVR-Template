# Grusel-Edition (Easter Egg)

Ein Grusel-Durchlauf durchs Haus, etwa 2 bis 3½ Minuten, sich steigernd.

## Starten und beenden

- **Start:** nur im einfachen Modus. Vom Startpunkt aus liegt vorne an der Hecke die Wärmepumpe,
  oben drauf ein roter Knopf. Hand an den Knopf, **Grip** drücken.
- **Vom Handy:** im Handy-Viewer der Schalter **sc**. Oranger Rand = wartet, orange gefüllt = läuft.
  Beginnt **sofort**, ohne Warten. Geht nur, solange die Brille im einfachen Modus ist.
- **Beginn:** ohne Knall und Schwarzblende. Licht und Himmel dämmern über 30 s weg, das Brummen
  schleicht sich ein.
- **Verzögerung:** Nach dem Knopf (nur ein Klick) sieht alles normal aus. Erst wenn die Person
  zusammengerechnet **15 s im Haus** war und gerade drinnen ist, geht es los. Wer vorher die
  Zombies startet oder in den vollen Modus wechselt, hebt das Warten auf.
- **Ende:** von selbst nach dem Finale.
- **Notaus:** **A eine Sekunde halten** (wechselt in den vollen Modus) oder den Knopf noch
  einmal drücken. Danach ist alles wie vorher: Licht, Türen, Raffstores, Möbel.
- **Desktop zum Testen:** Knopf anschauen, rechte Maustaste. Rücktaste bricht ab.

Wer frei herumläuft, sollte nicht allein sein: Bei Schreckmomenten schlagen Leute um sich oder
springen zurück. Vorher fragen, ob die Person das will.

Der zweite Modus (Zombies) steht in `zombie/README.md`; es läuft immer nur einer.

## Ablauf

| Stufe | Was passiert | Weiter, wenn |
|---|---|---|
| Dämmerung | Es wird langsam dunkel, leises Brummen, nach 10 s das erste Klopfen | nach 30 s (`UEBERGANG`) |
| 1 Unruhe | Klopfen von unten, Schritte oben, eine Tür geht von selbst auf | im Haus nach 38 s, sonst nach 75 s |
| 2 Haus lebt | Raffstores fahren zu, Türen knallen, fast dunkel, Taschenlampe in der rechten Hand, Flüstern | nach 25 s |
| 3 Begegnung | Atmen hinter einer Tür; wer näher als 2,3 m kommt, dem geht sie auf | nach der Begegnung; kommt 30 s niemand, erscheint er anderswo |
| 4 Er kommt näher | Er rückt nach, sobald man wegschaut; Herzschlag als Ton und Vibration; die Möbel verschwinden | ganz nah, sonst nach 45 s |
| 5 Finale | Dunkel, nur das rote Auge, dann steht er vor einem. Schwarz, Licht an, Vogelzwitschern | |

## Dateien

- `grusel.gd`: Ablauf (Autoload `Grusel` in `project.godot`; Zeiten stehen in `_wechsle`)
- `nacht.gd`: Shader für Dunkelheit und Taschenlampe
- `vermesser.gd`: die Figur, komplett im Code gebaut
- `schalter.gd`: Knopf auf der Wärmepumpe (Objekt `WP_*` im Modell)
- `sounds/`: erzeugt von `tools/grusel_sounds.py`; eigene Aufnahmen können die Dateien unter
  gleichem Namen ersetzen

Ganz entfernen: Ordner löschen und die Zeile `Grusel=` aus `project.godot` nehmen.
