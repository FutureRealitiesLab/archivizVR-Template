# Zombie-Modus (zweites Easter Egg)

Überleben mit wenig Munition. Die Zombies kommen in Wellen aus dem ganzen Haus, über alle
Treppen.

## Starten und beenden

- **Start:** nur im einfachen Modus. Im Büro (OG) liegt auf dem Schreibtisch eine Pistole.
  Hand hin, **Grip** drücken.
- **Vom Handy:** im Handy-Viewer der Schalter **zo**; die Pistole liegt dann sofort in der rechten
  Hand. Noch einmal drücken beendet.
- **Ende:** **A eine Sekunde halten** (voller Modus), oder dreimal erwischt werden. Danach ist
  alles wie vorher und die Pistole liegt wieder auf dem Tisch.
- **Desktop zum Testen:** Pistole anschauen, rechte Maustaste; linke Taste schießt, Rücktaste
  bricht ab.

Die Hand, die die Pistole nimmt, schießt mit **Trigger**. Gehen geht mit dem Trigger der
**anderen Hand**.

## Regeln

| Was | Wert |
|---|---|
| Munition | 6 Schuss am Start, höchstens 12 |
| Nachschub | 4 Schachteln zu 3 Schuss im Haus; im Vorbeigehen oder mit der Hand nehmen; Ersatz nach 25 s anderswo |
| Treffer | Kopf: sofort um. Körper: 2 Schüsse |
| Leben | 3; nach 20 s ohne Schlag kommt eines zurück |
| Wellen | 2 + Nummer der Welle, höchstens 6 gleichzeitig, jede etwas schneller |

Zimmertüren drücken die Zombies auf. Auf die Hochbett-Galerie kommen sie nicht.

## Dateien

- `zombies.gd`: Regeln und Ablauf (Autoload `Zombies`); die Zahlen stehen oben als Konstanten
- `zombie.gd`, `waffe.gd`, `munition.gd`, `anzeige.gd`: Figuren und Dinge, alle im Code gebaut
- `sounds/`: erzeugt von `tools/zombie_sounds.py`
- Dunkelheit und Lampe kommen aus `grusel/nacht.gd`
- `scripts/xr_locomotion.gd`: die Waffenhand geht nicht (Meta `waffe`)
