"""Je Bahn ein Flugzeug: vom Stand mit der Nase zur Halle bis zum Abheben nach rechts."""
import math
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy
from reisende import BAHNEN, dunkler
from werkstatt import *

# Wie in Modelle.swift.
BREIT, HOCH = 176, 140
FUSS = (88, 90)
SPALTEN, ZEILEN = 5, 3
KURSE = 12
NEIGUNGEN = (4, 8, 12)
GROESSE = 0.5


def flugzeug(x, y, s, kurs, neigung):
    """`kurs` 0 zeigt mit der Nase zur Halle, 1 nach rechts. `neigung` in Grad, Nase nach oben."""
    richtung = gruppe(x, y, 0, math.pi / 2 * (1 + kurs))
    richtung.scale = (GROESSE,) * 3
    g = gelenk((0, 0, 0), (0, math.radians(neigung), 0), richtung)
    r = 19
    kapsel(s["rumpf"], (-118, 0, 34), (92, 0, 34), r, g)
    kugel(s["rumpf"], (-124, 0, 33), (30, r, r - 0.5), g)
    kapsel(s["rumpf"], (92, 0, 34), (150, 0, 42), r - 0.4, g, 6)
    kugel(s["scheibe"], (-136, 0, 43), (9.5, 13.8, 8.4), g)
    # Lackierung: Heck und Bauch in der Farbe der Bahn, davor ein schmaler Streifen.
    kapsel(s["streifen"], (92, 0, 34), (150, 0, 42), r + 0.1, g, 6.5)
    walze(s["streifen"], (76, 0, 34), r + 0.3, 44, g, (0, math.pi / 2, 0))
    walze(s["streifen"], (46, 0, 34), r + 0.3, 7, g, (0, math.pi / 2, 0))
    walze(s["streifen"], (-15, 0, 33.8), r + 0.25, 214, g, (0, math.pi / 2, 0)).scale = (0.18, 1.0, 1)
    for i in range(24):
        for seite in (-1, 1):
            kugel(s["kabine"], (-100 + i * 8.4, seite * 17.4, 41.5), (2.3, 2, 3), g)
    for seite in (-1, 1):
        fl = gelenk((-6, seite * 14, 27), (0, 0, 0), g)
        netz = bpy.data.meshes.new("Flügel")
        t = seite
        netz.from_pydata([(w[0] / 10, w[1] * t / 10, w[2] / 10) for w in
                          ((-26, 0, 2), (34, 0, 2), (74, 118, 10), (54, 118, 10), (-26, 0, -2), (34, 0, -2), (74, 118, 8.6), (54, 118, 8.6))],
                         [], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
        netz.materials.append(s["fluegel"])
        o = bpy.data.objects.new("Flügel", netz)
        o.parent = fl
        bpy.context.scene.collection.objects.link(o)
        kanten(o, 0.8)
        quader(s["streifen"], (64, seite * 117, 15), (20, 2.4, 14), g, 0.9, (seite * -0.35, 0, 0))
        kugel(s["rot" if seite < 0 else "gruen"], (54, seite * 118.5, 10), 2.6, g)
        kapsel(s["streifen"], (-22, seite * 46, 18), (12, seite * 46, 18), 9.5, g, 7.5)
        kugel(s["scheibe"], (-31, seite * 46, 18), (2, 7, 7), g)
        quader(s["fluegel"], (143, seite * 22, 46), (17, 42, 1.8), g, 0.8, (0, 0, seite * -0.35))
    netz = bpy.data.meshes.new("Leitwerk")
    ecken = [(106, 48), (146, 48), (166, 96), (144, 96)]
    netz.from_pydata([(x / 10, d / 10, z / 10) for d in (-1.3, 1.3) for x, z in ecken], [],
                     [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    netz.materials.append(s["streifen"])
    o = bpy.data.objects.new("Leitwerk", netz)
    o.parent = g
    bpy.context.scene.collection.objects.link(o)
    kanten(o, 0.6)
    for px, py in ((-104, 0), (18, -12), (18, 12)):
        walze(s["reifen"], (px, py, 5), 5, 4, g, (math.pi / 2, 0, 0))
        walze(s["triebwerk"], (px, py, 12), 1.5, 14, g)


def lagen_stellen(s):
    lagen = [(i / (KURSE - 1), 0) for i in range(KURSE)] + [(1, n) for n in NEIGUNGEN]
    for i, (kurs, neigung) in enumerate(lagen):
        flugzeug(i % SPALTEN * BREIT + FUSS[0], i // SPALTEN * HOCH + FUSS[1], s, kurs, neigung)


def lichter(ziel, proben):
    """Nur was nachts leuchtet. Alles andere stanzt ein Loch, damit der Rumpf die Fenster dahinter verdeckt."""
    neu(licht=0, umgebung=0)
    loch = bpy.data.materials.new("Loch")
    loch.use_nodes = True
    knoten = loch.node_tree.nodes
    knoten.remove(knoten["Principled BSDF"])
    loch.node_tree.links.new(knoten.new("ShaderNodeHoldout").outputs[0], knoten["Material Output"].inputs["Surface"])
    s = {name: loch for name in ("rumpf", "streifen", "fluegel", "triebwerk", "reifen", "scheibe")}
    for name, wert in (("kabine", 0xFFD58A), ("rot", 0xFF4A3D), ("gruen", 0x35E08A)):
        s[name] = stoff(name, wert, 1, leuchten=1)
    lagen_stellen(s)
    rendere(ziel / "flugzeug-licht.png", SPALTEN * BREIT, ZEILEN * HOCH, 2, proben)


def bogen(bahn, ziel, proben):
    neu(licht=1.05, umgebung=0.52, strahl=(0.3, 0.3, -1))
    schattenboden()
    farbwert = dunkler(BAHNEN[bahn], 0.92)
    s = {"rumpf": stoff("Rumpf", 0xFBFCFE, 0.2, lack=0.8), "rot": stoff("Rot", 0xFF4A3D, 0.3, leuchten=1.5), "gruen": stoff("Grün", 0x35D07F, 0.3, leuchten=1.5), "scheibe": stoff("Scheibe", 0x1B222C, 0.08, lack=1),
         "streifen": stoff("Streifen", farbwert, 0.35, lack=0.5), "fluegel": stoff("Fluegel", 0xE6EAF0, 0.3, metall=0.15),
         "triebwerk": stoff("Triebwerk", 0x8E98A5, 0.3, metall=0.6), "reifen": stoff("Reifen", 0x16181B, 0.8),
         "kabine": stoff("Kabine", 0x2A3850, 0.15, lack=1)}
    lagen_stellen(s)
    datei = ziel / f"flugzeug-{bahn}.png"
    rendere(datei, SPALTEN * BREIT, ZEILEN * HOCH, 2, proben)
    saeume(datei, BREIT, HOCH, schaerfe=2)


if __name__ == "__main__":
    argumente = sys.argv[sys.argv.index("--") + 1:]
    for name in argumente[2:] or ["licht", *range(len(BAHNEN))]:
        if name == "licht":
            lichter(Path(argumente[0]), int(argumente[1]))
        else:
            bogen(int(name), Path(argumente[0]), int(argumente[1]))
