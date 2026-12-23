"""Körper der Reisenden: je Bahn ein Bogen mit Stehen und acht Schritten in acht Richtungen. Den Kopf setzt die App auf."""
import math
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy
from werkstatt import *

BREIT, HOCH = 52, 40
FUSS = (18, 33)
SPALTEN, ZEILEN = 13, 5
SCHRITTE, RICHTUNGEN = 8, 8
BAHNEN = [0x9A93EE, 0x3F92E8, 0xEE86AB, 0x2FB586,
          0xF2981B, 0xE75F5E, 0xA9AFB8]


def kopfschatten(eltern, z=39):
    """Unsichtbar, wirft aber den Schatten des Logos auf die Schultern."""
    kopf = quader(None, (0, 0, z + 3), (26, 8, 26), eltern, 5)
    kopf.visible_camera = False


def mensch(x, y, blick, phase, s):
    """`blick` 0 schaut nach hinten zum Schalter, `phase` None steht."""
    steht = phase is None
    w = 0 if steht else math.sin(phase)
    hub = 0 if steht else abs(math.cos(phase)) * 1.1
    g = gruppe(x, y, drehung=blick)
    for seite in (-1, 1):
        schwung = w * seite
        huefte = gelenk((seite * 3.4, 0, 10.5 + hub), (schwung * 0.62, 0, 0), g)
        beugung = 0 if steht else max(0, -math.cos(phase) * seite) * 0.75
        kapsel(s["hose"], (0, 0, 0), (0, 0, -4), 3.0, huefte, 2.8)
        knie = gelenk((0, 0, -4), (-beugung, 0, 0), huefte)
        kapsel(s["hose"], (0, 0, 0), (0, 0, -3), 2.8, knie, 2.6)
        kugel(s["schuh"], (0, 1.3, -4.9), (3.0, 4.3, 2.3), knie)
        schulter = gelenk((seite * 7.6, 0, 22 + hub), (-schwung * 0.75, seite * -0.2, 0), g)
        kapsel(s["jacke"], (0, 0, 0), (0, 0.4, -7.5), 2.7, schulter, 2.4)
        kugel(s["haut"], (0, 0.8, -10.4), 2.35, schulter)
    rumpf = gelenk((0, 0, hub), (0 if steht else -0.07, 0, w * 0.12), g)
    kugel(s["jacke"], (0, 0, 15), (8.4, 6.6, 7.2), rumpf)
    kugel(s["jacke"], (0, 0, 20), (8.2, 6.2, 6.6), rumpf)
    walze(s["bund"], (0, 0, 9.9), 6.9, 2.2, rumpf)
    kugel(s["bund"], (0, 0, 25.6), (5.4, 4.8, 2.4), rumpf)
    # Rucksack auf dem Rücken, vorn nur die Träger und der Reißverschluss.
    quader(s["sack"], (0, -7.6, 17.3), (11.5, 6, 13), rumpf, 2.9)
    quader(s["fach"], (0, -10.9, 14.6), (8.4, 2, 5.6), rumpf, 1)
    kugel(s["gold"], (0, -12, 17.2), 0.75, rumpf)
    rohr(s["fach"], [(-2, -7.5, 23.5), (-1.6, -8.4, 25.8), (1.6, -8.4, 25.8), (2, -7.5, 23.5)], 0.7, rumpf)
    for seite in (-1, 1):
        rohr(s["sack"], [(seite * 4.6, -5, 23.5), (seite * 4.9, 0, 26.2), (seite * 5, 5, 22.5), (seite * 5.4, 6.3, 17), (seite * 6, 4, 12)], 1.05, rumpf)
    rohr(s["gold"], [(0, 6.4, 24), (0, 6.9, 19), (0, 6.8, 12)], 0.42, rumpf)
    kopfschatten(rumpf)


KOFFER = (48, 48)
KOFFERFUSS = (24, 32)
KOFFERRICHTUNGEN = 16


def koffer(ziel, proben):
    """Rollkoffer in sechzehn Richtungen, 0 wird nach hinten zum Schalter gezogen. Wo er steht, bestimmt die App."""
    neu(strahl=(0.24, 0.27, -1))
    schattenboden()
    s = {"schale": stoff("Schale", 0xD3D9E0, 0.28, metall=0.75), "rille": stoff("Rille", 0x98A2AE, 0.35, metall=0.8), "gummi": stoff("Gummi", 0x1C1F25, 0.6),
         "ecke": stoff("Ecke", 0x6E7885, 0.3, metall=0.8), "aufkleber": stoff("Aufkleber", 0xF2B632, 0.5)}
    for d in range(KOFFERRICHTUNGEN):
        g = gruppe(d % 4 * KOFFER[0] + KOFFERFUSS[0], d // 4 * KOFFER[1] + KOFFERFUSS[1], drehung=-2 * math.pi * d / KOFFERRICHTUNGEN)
        k = gelenk((0, 0, 1.6), (-0.3, 0, 0), g)
        quader(s["schale"], (0, 0, 7.6), (9.6, 5.8, 13.2), k, 1.7)
        for i in range(4):
            quader(s["rille"], (-3 + i * 2, 0, 7.6), (0.55, 6.3, 11.4), k, 0.2)
        quader(s["ecke"], (0, 0, 7.6), (9.9, 1, 13.5), k, 0.4)
        kugel(s["aufkleber"], (1.6, -3.15, 10), (1.8, 0.4, 1.8), k)
        for seite in (-1, 1):
            kugel(s["gummi"], (seite * 3.6, 0, 0.3), (1.1, 1.7, 1.7), k)
            kapsel(s["ecke"], (seite * 2.2, 1.4, 13.5), (seite * 2.2, 1.4, 19.4), 0.45, k)
        kapsel(s["gummi"], (-2.4, 1.4, 19.6), (2.4, 1.4, 19.6), 0.95, k)
    rendere(ziel / "koffer.png", 4 * KOFFER[0], 4 * KOFFER[1], 3, proben)
    saeume(ziel / "koffer.png", *KOFFER)


def geist(x, y, blick, phase, s):
    """Der Test ist weg, sein Browser spukt weiter: Tuch mit welligem Saum, schwebt ohne Beine."""
    welle = phase or 0
    g = gruppe(x, y, 3.5 + math.sin(welle) * 0.8, blick)
    ringe, ecken = 22, 64
    punkte, flaechen = [], []
    for r in range(ringe + 1):
        t = r / ringe
        for e in range(ecken):
            a = 2 * math.pi * e / ecken
            falten = math.sin(a * 6 + welle) * 1.35 * t ** 2.2
            breite = 8.6 * math.sin(min(1, t * 2.1 + 0.04) * math.pi / 2) * (1 + 0.16 * t * t) + falten
            z = 25 * (1 - t ** 1.25) + (math.sin(a * 6 + welle + 1.2) * 1.5 * t ** 6)
            punkte.append((math.cos(a) * breite / 10, (math.sin(a) * breite * 0.82 - (0 if phase is None else 3.2 * t ** 3)) / 10, z / 10))
    for r in range(ringe):
        for e in range(ecken):
            n = (e + 1) % ecken
            flaechen.append((r * ecken + e, r * ecken + n, (r + 1) * ecken + n, (r + 1) * ecken + e))
    netz = bpy.data.meshes.new("Tuch")
    netz.from_pydata(punkte, [], flaechen)
    netz.shade_smooth()
    netz.materials.append(s["tuch"])
    o = bpy.data.objects.new("Tuch", netz)
    o.parent = g
    bpy.context.scene.collection.objects.link(o)
    for seite in (-1, 1):
        arm = gelenk((seite * 7.4, 1, 18), (0.5 + math.sin(welle + seite) * 0.12, seite * -0.9, 0), g)
        kapsel(s["tuch"], (0, 0, 0), (0, 0, -5), 2.6, arm, 1.7)
    kopfschatten(g, 36)


def dunkler(hexwert, anteil):
    return sum(int((hexwert >> k & 0xFF) * anteil) << k for k in (16, 8, 0))


def bogen(name, ziel, proben):
    # Steiles Licht hält den Schatten kurz, sonst fällt er in die Nachbarzelle.
    farbwert = BAHNEN[0 if name == "geister" else int(name)]
    neu(strahl=(0.24, 0.27, -1))
    schattenboden()
    s = {"jacke": stoff("Jacke", farbwert, 0.75, samt=0.35), "bund": stoff("Bund", farbwert, 0.8),
         "hose": stoff("Hose", 0x2E3A55, 0.8, samt=0.2), "schuh": stoff("Schuh", 0xF4F5F7, 0.45),
         "haut": stoff("Haut", 0xF3C29B, 0.55), "sack": stoff("Sack", 0x4A3B33, 0.65), "fach": stoff("Fach", 0x6B5547, 0.65),
         "gold": stoff("Gold", 0xFFCB45, 0.25, metall=0.8), "tuch": stoff("Tuch", 0xC9C4FF, 0.5, leuchten=0.12, deckung=0.86)}
    male_um(s["bund"], dunkler(farbwert, 0.72))
    male_um(s["sack"], dunkler(farbwert, 0.82))
    male_um(s["fach"], dunkler(farbwert, 0.64))
    baue = geist if name == "geister" else mensch
    posen = [(0, None)] + [(-2 * math.pi * d / RICHTUNGEN, 2 * math.pi * p / SCHRITTE) for d in range(RICHTUNGEN) for p in range(SCHRITTE)]
    for i, (blick, phase) in enumerate(posen):
        baue(i % SPALTEN * BREIT + FUSS[0], i // SPALTEN * HOCH + FUSS[1], blick, phase, s)
    datei = ziel / f"reisende-{name}.png"
    rendere(datei, SPALTEN * BREIT, ZEILEN * HOCH, 3, proben)
    saeume(datei, BREIT, HOCH)


if __name__ == "__main__":
    argumente = sys.argv[sys.argv.index("--") + 1:]
    for name in argumente[2:] or ["geister", "koffer", *map(str, range(len(BAHNEN)))]:
        (koffer if name == "koffer" else lambda *wohin: bogen(name, *wohin))(Path(argumente[0]), int(argumente[1]))
