"""Erzeugt die Geräusche des Zombie-Modus (zombie/sounds/*.wav), Bausteine aus grusel_sounds.py.

Aufruf aus dem Projektordner:  python tools/zombie_sounds.py
"""
import numpy as np

import grusel_sounds as g

g.ZIEL = g.ZIEL.parent.parent / "zombie" / "sounds"
rng = np.random.default_rng(1968)


def stimme(sek, von, bis, rau=1.0):
    """Kehliges Stöhnen: Sägezahn mit wackelnder Tonhöhe durch zwei Formanten."""
    t = g.zeit(sek)
    f = np.linspace(von, bis, len(t)) * (1 + 0.05 * g.filtern(rng.standard_normal(len(t)), 1, 9) * 8)
    phase = np.cumsum(f) / g.RATE
    roh = 2 * (phase % 1) - 1 + rau * g.rauschen(sek, 100, 1500)
    ton = g.filtern(roh, 350, 650) + 0.6 * g.filtern(roh, 900, 1300) + 0.3 * g.filtern(roh, 80, 200)
    huelle = np.sin(np.pi * np.clip(t / sek, 0, 1) ** 0.7) ** 0.8
    return ton * huelle * (0.8 + 0.2 * np.sin(2 * np.pi * 23 * t))


def main():
    g.ZIEL.mkdir(parents=True, exist_ok=True)

    g.schreibe("stoehnen1", g.hall(stimme(1.6, 95, 70), 0.6, 0.25), 0.7)
    g.schreibe("stoehnen2", g.hall(stimme(1.1, 120, 90, 1.6), 0.6, 0.25), 0.7)
    g.schreibe("stoehnen3", g.hall(stimme(2.2, 75, 105, 0.7), 0.6, 0.25), 0.7)
    g.schreibe("sterben", g.hall(g.mische(1.8, (0, stimme(1.4, 130, 45, 1.8)), (1.1, g.schlag(55, 0.6, 1.0))), 0.8, 0.3), 0.8)

    t = g.zeit(0.5)
    schuss = g.rauschen(0.5, 120, 7000) * np.exp(-t * 28) * 1.6 + g.schlag(75, 0.5, 1.0)
    g.schreibe("schuss", g.hall(np.tanh(2 * schuss), 1.0, 0.4), 0.95)

    g.schreibe("leer", g.klick(1800, 0.08), 0.5)
    g.schreibe("laden", g.mische(0.45, (0.0, g.klick(1100, 0.1)), (0.16, g.klick(700, 0.1) + 0.5 * g.schlag(200, 0.1))), 0.7)
    g.schreibe("treffer", g.mische(0.3, (0.0, g.schlag(110, 0.25, 1.2))), 0.8)
    g.schreibe("schaden", g.hall(g.mische(0.8, (0.0, g.schlag(60, 0.4, 1.5)), (0.05, g.rauschen(0.4, 200, 900) * np.sin(np.pi * g.zeit(0.4) / 0.4))), 0.5, 0.2), 0.9)

    t = g.zeit(2.2)
    horn = sum(np.sign(np.sin(2 * np.pi * f * t)) for f in (98, 146.8, 103.8))
    horn = g.filtern(horn, 60, 700) * np.sin(np.pi * t / 2.2) ** 0.5
    g.schreibe("welle", g.hall(horn, 1.6, 0.5), 0.6)


if __name__ == "__main__":
    main()
