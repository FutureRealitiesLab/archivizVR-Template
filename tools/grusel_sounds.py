"""Erzeugt die Geräusche der Grusel-Edition (grusel/sounds/*.wav) rein rechnerisch.

Aufruf aus dem Projektordner:  python tools/grusel_sounds.py
Braucht numpy. Eigene Aufnahmen können die Dateien unter gleichem Namen ersetzen.
"""
import wave
from pathlib import Path

import numpy as np

RATE = 22050
ZIEL = Path(__file__).resolve().parent.parent / "grusel" / "sounds"
rng = np.random.default_rng(666)


def zeit(sek):
    return np.arange(int(sek * RATE)) / RATE


def filtern(x, unten, oben):
    """Bandpass per FFT, weiche Flanken."""
    spektrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    g = 1 / (1 + (unten / np.maximum(f, 1e-3)) ** 6) / (1 + (f / oben) ** 6)
    return np.fft.irfft(spektrum * g, len(x))


def rauschen(sek, unten, oben):
    y = filtern(rng.standard_normal(int(sek * RATE)), unten, oben)
    return y / np.abs(y).max()


def hall(x, sek=0.9, anteil=0.35):
    t = zeit(sek)
    antwort = filtern(rng.standard_normal(len(t)), 100, 4000) * np.exp(-t * 6 / sek)
    antwort /= np.sqrt(np.sum(antwort ** 2))
    n = len(x) + len(t) - 1
    nass = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(antwort, n), n)
    trocken = np.pad(x, (0, n - len(x)))
    return trocken + anteil * nass


def mische(laenge, *teile):
    """teile = (Startzeit, Signal)"""
    y = np.zeros(int(laenge * RATE))
    for start, x in teile:
        a = int(start * RATE)
        b = min(len(y), a + len(x))
        y[a:b] += x[:b - a]
    return y


def schreibe(name, x, pegel=0.8, rand=True):
    x = x / max(np.abs(x).max(), 1e-9) * pegel
    if rand:    # keine Knackser an Anfang und Ende
        k = int(0.004 * RATE)
        x[:k] *= np.linspace(0, 1, k)
        x[-k:] *= np.linspace(1, 0, k)
    with wave.open(str(ZIEL / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def schlag(f=90, sek=0.35, holz=0.5):
    t = zeit(sek)
    tief = np.sin(2 * np.pi * f * t * np.exp(-t * 1.5)) * np.exp(-t * 18)
    return tief + holz * rauschen(sek, 150, 1400) * np.exp(-t * 45)


def klick(f=2200, sek=0.05):
    t = zeit(sek)
    return (np.sin(2 * np.pi * f * t) * 0.5 + rauschen(sek, 1500, 8000)) * np.exp(-t * 120)


def main():
    ZIEL.mkdir(parents=True, exist_ok=True)

    # Brummen, nahtlose Schleife: nur ganze Schwingungen in 8 s, Rauschen per FFT periodisch
    t = zeit(8)
    brumm = sum(a * np.sin(2 * np.pi * f * t) for f, a in
                [(46.0, 1.0), (46.5, 0.8), (69.25, 0.5), (92.125, 0.25), (138.375, 0.1)])
    brumm *= 0.8 + 0.2 * np.sin(2 * np.pi * 0.25 * t)
    schreibe("drohne", brumm + 1.2 * rauschen(8, 40, 220), 0.6, rand=False)

    schreibe("klopfen", hall(mische(1.6, (0.0, schlag()), (0.42, schlag()), (0.84, schlag(80)))))
    schreibe("schritte", hall(mische(4.0, *[(i * 0.72 + rng.random() * 0.06,
                                              schlag(62 + 6 * (i % 2), 0.4, 0.25)) for i in range(5)])))

    # Knarren: Haften und Rutschen, unregelmäßige Impulse mit wandernder Frequenz
    t = zeit(1.8)
    takt = 38 + 55 * np.sin(np.pi * t / 1.8) ** 2 + 8 * filtern(rng.standard_normal(len(t)), 1, 12) * 6
    phase = np.cumsum(np.maximum(takt, 10)) / RATE
    impulse = (np.diff(np.floor(phase), prepend=0) > 0).astype(float)
    ton = np.exp(-zeit(0.03) * 160) * np.sin(2 * np.pi * 620 * zeit(0.03))
    ton += 0.6 * np.exp(-zeit(0.03) * 200) * np.sin(2 * np.pi * 1370 * zeit(0.03))
    knarr = np.convolve(impulse, ton)[:len(t)] * np.sin(np.pi * t / 1.8) ** 0.4
    schreibe("knarren", hall(knarr, 0.6, 0.25), 0.7)

    t = zeit(0.6)
    knall = schlag(70, 0.6, 1.4) + rauschen(0.6, 80, 3000) * np.exp(-t * 25)
    schreibe("knall", hall(knall, 1.6, 0.6), 0.95)

    t = zeit(5.0)
    motor = (np.sign(np.sin(2 * np.pi * 96 * t)) * 0.25 + np.sin(2 * np.pi * 192 * t) * 0.2)
    motor = filtern(motor, 60, 900) + rauschen(5.0, 700, 2500) * 0.25 * (np.sin(2 * np.pi * 11 * t) > 0.6)
    motor *= np.clip(t * 8, 0, 1) * np.clip((5.0 - t) * 8, 0, 1)
    schreibe("rollladen", motor, 0.45)

    # Atmen, Schleife: ein (heller), aus (dunkler, rasselnd)
    ein = rauschen(1.4, 500, 2600) * np.sin(np.pi * zeit(1.4) / 1.4) ** 2 * 0.55
    ta = zeit(1.9)
    aus = rauschen(1.9, 180, 1100) * np.sin(np.pi * ta / 1.9) ** 1.5
    aus *= 0.75 + 0.25 * np.sign(np.sin(2 * np.pi * 27 * ta))
    schreibe("atmen", mische(4.0, (0.1, ein), (1.8, aus)), 0.6, rand=False)

    # Flüstern: Rauschen durch wandernde Formanten, in Silben
    silben = []
    start = 0.0
    for f1, f2 in [(700, 1100), (300, 2300), (500, 900), (350, 1900), (750, 1300), (300, 800)]:
        d = 0.16 + rng.random() * 0.14
        x = rauschen(d, f1 * 0.8, f1 * 1.25) + 0.8 * rauschen(d, f2 * 0.85, f2 * 1.2)
        x += 0.25 * rauschen(d, 3500, 7000)
        silben.append((start, x * np.sin(np.pi * zeit(d) / d) ** 1.5))
        start += d + 0.04
    schreibe("fluestern", hall(mische(start + 0.1, *silben), 0.7, 0.4), 0.55)

    # Zollstock: hölzerne Gelenke klappen
    schreibe("klacken", hall(mische(0.9, *[(s, klick(900 + 500 * rng.random(), 0.08) + schlag(420, 0.08, 0.8))
                                           for s in (0.0, 0.11, 0.17, 0.34, 0.62)]), 0.5, 0.3))

    schreibe("herz", mische(0.6, (0.0, schlag(55, 0.3, 0.05)), (0.17, 0.75 * schlag(48, 0.3, 0.05))), 0.9)

    t = zeit(1.4)
    schrei = sum(np.sin(2 * np.pi * f * t * (1 + 0.12 * t) + 3 * np.sin(2 * np.pi * 31 * t))
                 for f in (523, 554, 740, 1109, 1175, 1661))
    schrei += 5 * rauschen(1.4, 900, 6000)
    schrei = np.tanh(schrei) * np.clip(t * 200, 0, 1) * np.exp(-t * 1.6)
    schreibe("schrei", hall(schrei, 1.2, 0.5), 0.95)

    t = zeit(1.6)
    f = 220 * np.exp(-t * 2.2) + 24
    fall = np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-t * 1.4)
    schreibe("strom_aus", hall(mische(2.0, (0.0, schlag(60, 0.5, 1.2)), (0.05, fall)), 1.4, 0.4), 0.9)

    t = zeit(1.2)
    an = np.repeat(rng.random(int(len(t) / 500) + 1) > 0.45, 500)[:len(t)]
    summen = np.tanh(4 * np.sin(2 * np.pi * 100 * t)) * 0.4 + rauschen(1.2, 2000, 9000) * 0.6
    schreibe("flackern", summen * filtern(an.astype(float), 0.01, 300), 0.45)

    schreibe("schalter", mische(0.25, (0.0, klick(1500)), (0.09, klick(900, 0.1) + 0.6 * schlag(120, 0.1))), 0.7)

    zwitschern = []
    for i, s in enumerate((0.1, 0.32, 0.55, 1.3, 1.5, 2.4)):
        t = zeit(0.14)
        f = 3200 + 900 * np.sin(np.pi * t / 0.14 * (1 + i % 3)) + 200 * (i % 2)
        zwitschern.append((s, np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.sin(np.pi * t / 0.14) ** 2))
    schreibe("vogel", mische(3.0, *zwitschern), 0.35)


if __name__ == "__main__":
    main()
