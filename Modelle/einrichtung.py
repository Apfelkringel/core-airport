"""Schalter mit Beamten, Tor, Absperrbänder und Schilder. Zellen und Bezugspunkte stehen genauso in Modelle.swift."""
import math
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy
from werkstatt import *
from reisende import BAHNEN, dunkler

# Wie in Hallenplan.swift.
DURCHGANG, REIHE, BREITE, SCHRAEGE = 40, 54, 104, 0.2


# --- Schalter -------------------------------------------------------------

THEKE = (124, 132)
THEKENFUSS = 124


# Fünf Leute teilen sich die Schalter: Haut, Nase, Wange, Haar, Frisur, Bart, Brille, Mütze.
BEAMTE = [
    (0xF9C67A, 0xEFA95C, 0xF59A74, 0x5A3A22, "kurz", "schnauzer", False, True),
    (0x8C5A3A, 0x7A4A2E, 0xA8593F, 0x17130F, "dutt", None, True, False),
    (0xFFDCBC, 0xF6BE98, 0xF8A08A, 0xC4562A, "lang", None, False, True),
    (0xD2935C, 0xBC7C48, 0xD97C58, 0x1D1714, "kurz", "vollbart", False, True),
    (0xF3C9A2, 0xE4AD82, 0xEE9A80, 0xD8D9DC, "lang", None, True, False),
]


def frisur(k, s, schnitt, bart, brille, muetze):
    haar = s["haar"]
    kugel(haar, (0, 2.2, 11.4), (14.3, 12.4, 12.6), k)
    if not muetze:
        kugel(haar, (0, 1.4, 15.6), (14.6, 12.4, 9.6), k)
        for seite, breite in ((-1, 8.6), (1, 7.4)):
            kugel(haar, (seite * 5.6, -5.6, 18.4), (breite, 6.8, 4.8), k, (0.3, seite * 0.34, 0))
    if schnitt == "dutt":
        kugel(haar, (0, 3, 28), (6.8, 6.4, 6.2), k)
        walze(s["krawatte"], (0, 3, 23.4), 4.6, 2, k)
    if schnitt == "lang":
        for seite in (-1, 1):
            kugel(haar, (seite * 13, 1.6, 4), (3.6, 7, 12.4), k, (0, seite * -0.08, 0))
        kugel(haar, (0, 6, 2), (14, 7.6, 14), k)
    if bart == "schnauzer":
        for seite in (-1, 1):
            kugel(haar, (seite * 2.9, -12.7, 3.9), (3.5, 1.5, 1.5), k, (0, seite * 0.26, 0))
    if bart == "vollbart":
        kugel(haar, (0, -2.6, 0.2), (12.7, 10.6, 7), k)
        for seite in (-1, 1):
            kugel(haar, (seite * 12, -3, 5), (2.4, 4.6, 6), k)
            kugel(haar, (seite * 2.8, -12.4, 4.2), (3.2, 1.3, 1.2), k, (0, seite * 0.2, 0))
    if brille:
        for seite in (-1, 1):
            ring = [(seite * 5.2 + 3.9 * math.cos(a), -13.1 + 0.9 * abs(math.cos(a)), 9 + 3.7 * math.sin(a)) for a in (2 * math.pi * i / 12 for i in range(12))]
            rohr(s["gestell"], ring, 0.55, k, zyklisch=True)
            kapsel(s["gestell"], (seite * 9, -12, 9.6), (seite * 13.4, -1, 10), 0.5, k)
        kapsel(s["gestell"], (-1.4, -13.4, 9.6), (1.4, -13.4, 9.6), 0.5, k)


def beamter(g, s, aussehen, arm=0.0, schlaeft=False):
    """`arm` 0 liegt auf dem Tisch, 1 holt mit dem Stempel aus, -0.15 drückt ihn auf."""
    arme, g = g, gelenk((0, 0, 7), (0, 0, 0), g)
    kugel(s["uniform"], (0, 0, 36), (13.2, 9.5, 14), g)
    kugel(s["uniform"], (0, 0, 28), (13.6, 10, 14), g)
    quader(s["hemd"], (0, -9.1, 43), (7.4, 2.2, 8), g, 1, (0.35, 0, 0))
    quader(s["krawatte"], (0, -10.4, 41.5), (2.6, 1.6, 9), g, 0.7, (0.3, 0, 0))
    for seite in (-1, 1):
        quader(s["kragen"], (seite * 3.9, -9.6, 44.6), (4.4, 2, 7.5), g, 0.9, (0.35, 0, seite * 0.35))
        quader(s["gold"], (seite * 10.4, 0, 46.2), (6, 7, 1.6), g, 0.7, (0, seite * 0.42, 0))

    k = gelenk((0, -2, 42) if schlaeft else (0, 0, 46), (-0.1, 0.3, 0.15) if schlaeft else (-0.38, 0, 0), g)
    kugel(s["haut"], (0, 0, 10), (13.6, 12.2, 13), k)
    kugel(s["haut"], (0, -0.4, 6.5), (13.8, 12.4, 10.5), k)
    for seite in (-1, 1):
        kugel(s["haut"], (seite * 13.4, 0.5, 8.5), (2.6, 2.4, 3.3), k)
        kugel(s["wange"], (seite * 8.2, -10.1, 5.2), (2.7, 1.2, 1.9), k, (0, 0, seite * 0.6))
        if schlaeft:
            rohr(s["auge"], [(seite * 7.2, -11.3, 9.2), (seite * 5, -12.4, 7.9), (seite * 2.8, -12.5, 9.2)], 0.6, k)
        else:
            kugel(s["auge"], (seite * 5, -11.8, 9), (1.75, 1.0, 2.35), k, (0, 0, seite * 0.35))
            kugel(s["glanz"], (seite * 5 + 0.6, -12.8, 10), 0.6, k)
    kugel(s["nase"], (0, -12.9, 6.4), (1.7, 1.4, 1.4), k)
    if schlaeft:
        kugel(s["auge"], (0.4, -12.2, 2.4), (1.4, 0.9, 1.6), k)
    else:
        rohr(s["auge"], [(-3.4, -12.0, 3.4), (0, -13.4, 1.0), (3.4, -12.0, 3.4)], 0.6, k)

    frisur(k, s, *aussehen[4:])
    if aussehen[-1]:
        muetze = gelenk((0, 2, 17), (-0.1, 0, 0), k)
        walze(s["band"], (0, 0, 1.6), 13.1, 5, muetze)
        kugel(s["muetze"], (0, 0.8, 6.8), (16.4, 15.4, 5.6), muetze)
        kugel(s["muetze"], (0, -3, 9.2), (12, 10, 5), muetze)
        kugel(s["schirm"], (0, -9.6, -0.4), (10.8, 6.4, 1.4), muetze, (0.12, 0, 0))
        kugel(s["gold"], (0, -13.6, 7), (2.7, 1.2, 3), muetze)
        kugel(s["muetze"], (0, -14.6, 7), (1.1, 0.7, 1.3), muetze)
        rohr(s["gold"], [(-12.4, -5, 1), (-7, -12.4, 1.2), (0, -13.9, 1.3), (7, -12.4, 1.2), (12.4, -5, 1)], 0.6, muetze)

    # Linke Hand liegt auf, die rechte führt den Stempel.
    kapsel(s["uniform"], (-12.5, -1, 48), (-14, -11, 42), 4.2, arme, 3.3)
    kugel(s["handschuh"], (-11.5, -15.5, 41.6), (3.6, 4, 2.9), arme)
    hebt = arm * 15
    kapsel(s["uniform"], (12.5, -1, 48), (16.5, -9, 43 + hebt * 0.6), 4.2, arme, 3.3)
    kapsel(s["uniform"], (16.5, -9, 43 + hebt * 0.6), (15.5, -13.5, 46 + hebt), 3.3, arme, 3)
    kugel(s["handschuh"], (15.5, -16.5, 47 + hebt), (3.5, 3.6, 3.3), arme)
    walze(s["holz"], (15.5, -17, 44.5 + hebt), 1.5, 7, arme)
    walze(s["krawatte"], (15.5, -17, 41.3 + hebt), 3.8, 2.6, arme)


def theke(x, y, s, aussehen, **haltung):
    """`y` ist die vordere untere Kante."""
    g = gruppe(x, y)
    beamter(gelenk((0, 40, 0), (0, 0, 0), g), s, aussehen, **haltung)
    quader(s["front"], (0, 14, 17), (62, 26, 34), g, 2.4)
    for i in range(13):
        quader(s["latte"], (-27.6 + i * 4.6, 0.7, 12.5), (3.4, 1.8, 21), g, 0.7)
    quader(s["sockel"], (0, 1.2, 1.7), (60, 2.6, 3.4), g, 0.5)
    quader(s["platte"], (0, 13.5, 36.2), (68, 32, 4.4), g, 2)
    # Rinne für den Balken der Bedienzeit.
    quader(s["rinne"], (0, 0.2, 28.4), (58, 2, 6.4), g, 1)
    # Bildschirm von hinten, Stempelkissen, Bordkarten.
    schirm = gelenk((-22.5, 13, 38.4), (0, 0, 0.42), g)
    walze(s["metall"], (0, 0, 0.6), 4.6, 1.2, schirm)
    walze(s["metall"], (0, 0, 4), 1.1, 7, schirm)
    quader(s["geraet"], (0, 0.6, 11.5), (17, 2.2, 12), schirm, 1.1, (-0.12, 0, 0))
    kugel(s["leuchte"], (0, -0.8, 11.5), (1.4, 0.6, 1.4), schirm)
    quader(s["geraet"], (15.5, 23, 38.9), (10, 8, 1.6), g, 0.6)
    for i, d in enumerate((0.1, -0.12, 0.05)):
        quader(s["papier"], (24.5, 11, 38.8 + i * 0.6), (9, 5.5, 0.5), g, 0.2, (0, 0, d))
    if haltung.get("schlaeft"):
        for i, (dx, dz) in enumerate(((17, 68), (24, 78), (32, 90))):
            schrift = bpy.data.curves.new("Z", "FONT")
            schrift.body = "z"
            schrift.size = (0.95 + i * 0.35)
            schrift.extrude = 0.1
            schrift.bevel_depth = 0.035
            schrift.materials.append(s["schlaf"])
            o = bpy.data.objects.new("Z", schrift)
            o.location = Vector((dx, 30, dz)) / EINHEIT
            o.rotation_euler = Euler((math.pi / 2 - BLICK, 0, 0.0))
            o.parent = g
            o.visible_shadow = False
            bpy.context.scene.collection.objects.link(o)
    return g


def schalterstoffe(aussehen):
    haut, nase, wange, haar = aussehen[:4]
    return {"uniform": stoff("Uniform", 0x2A4C8C, 0.7, samt=0.3), "hemd": stoff("Hemd", 0xF7F9FC, 0.7),
         "krawatte": stoff("Krawatte", 0xD0402E, 0.5), "kragen": stoff("Kragen", 0x1E3A70, 0.7),
         "gold": stoff("Gold", 0xFFC93C, 0.22, metall=0.85), "haut": stoff("Haut", haut, 0.5),
         "nase": stoff("Nase", nase, 0.45), "wange": stoff("Wange", wange, 0.7),
         "auge": stoff("Auge", 0x1B1D22, 0.12, lack=1), "glanz": stoff("Glanz", 0xFFFFFF, 0.3, leuchten=1),
         "muetze": stoff("Mütze", 0x2C55A3, 0.6, samt=0.3), "band": stoff("Mützenband", 0x162C57, 0.5),
         "schirm": stoff("Schirm", 0x101319, 0.12, lack=1), "handschuh": stoff("Handschuh", 0xFFFFFF, 0.7),
         "haar": stoff("Haar", haar, 0.6, samt=0.3), "gestell": stoff("Gestell", 0x23262D, 0.25, lack=0.6),
         "holz": stoff("Holz", 0x7A4A28, 0.4, lack=0.5), "front": stoff("Front", 0x23314F, 0.6),
         "latte": stoff("Latte", 0x35497A, 0.45, lack=0.35), "sockel": stoff("Sockel", 0xD0A65F, 0.3, metall=0.9),
         "platte": stoff("Platte", 0xF8F5EF, 0.15, lack=0.8), "rinne": stoff("Rinne", 0x14161A, 0.35),
         "metall": stoff("Metall", 0xB9C0C9, 0.25, metall=0.9), "geraet": stoff("Gerät", 0x2B2F37, 0.35),
         "leuchte": stoff("Leuchte", 0xDDE6F2, 0.3, leuchten=1.2), "papier": stoff("Papier", 0xFFFFFF, 0.8),
         "schlaf": stoff("Schlaf", 0x9CC4FF, 0.5, leuchten=0.5)}


def schalter(ziel, proben, wer=range(len(BEAMTE))):
    for nummer in wer:
        beamtenbogen(ziel, proben, nummer)


def beamtenbogen(ziel, proben, nummer):
    neu()
    schattenboden()
    aussehen = BEAMTE[nummer]
    s = schalterstoffe(aussehen)
    haltungen = [dict(), dict(arm=0.45), dict(arm=1), dict(arm=0.4), dict(arm=-0.12), dict(arm=0.2), dict(schlaeft=True)]
    b, h = THEKE
    for i, haltung in enumerate(haltungen):
        theke((i % 4 + 0.5) * b, i // 4 * h + THEKENFUSS, s, aussehen, **haltung)
    datei = ziel / f"schalter-{nummer}.png"
    rendere(datei, 4 * b, 2 * h, 3, proben)
    saeume(datei, b, h)


# --- Tor --------------------------------------------------------------------

def tor(ziel, proben):
    neu(umgebung=0.6)
    s = {"rahmen": stoff("Rahmen", 0xAEB6C1, 0.3, metall=0.75), "innen": stoff("Innen", 0xFFE2AE, 0.8, leuchten=0.4),
         "teppich": stoff("Teppich", 0x9A6B3F, 0.9), "glas": stoff("Glas", 0xBFE3F5, 0.05, deckung=0.35),
         "gruen": stoff("Grün", 0x1FA25C, 0.4, leuchten=0.9), "weiss": stoff("Weiß", 0xFFFFFF, 0.4, leuchten=1.4),
         "wand": stoff("Wand", 0xE8D3B0, 0.8)}
    g = gruppe(26, 78)
    quader(s["innen"], (0, 26, 25), (36, 1, 50), g, 0.2)
    quader(s["teppich"], (0, 13, 0.3), (36, 28, 0.6), g, 0.1)
    for seite in (-1, 1):
        quader(s["wand"], (seite * 17.5, 13, 34), (1, 27, 50), g, 0.2)
        quader(s["rahmen"], (seite * 19, -1, 36), (5, 5, 72), g, 1.4)
        quader(s["glas"], (seite * 13.2, 2, 33), (8, 0.8, 65), g, 0.3)
        quader(s["rahmen"], (seite * 9.4, 2, 33), (0.9, 1.4, 65), g, 0.3)
    quader(s["rahmen"], (0, -1, 72), (43, 6, 14), g, 1.6)
    quader(s["gruen"], (0, -4.4, 72), (31, 1.6, 9.4), g, 1.4)
    quader(s["weiss"], (-2.5, -5.6, 72), (13, 0.8, 1.9), g, 0.3)
    for seite in (-1, 1):
        quader(s["weiss"], (3.6, -5.6, 72 + seite * 1.9), (6.6, 0.8, 1.9), g, 0.3, (0, seite * 0.75, 0))
    rendere(ziel / "tor.png", 52, 84, 3, proben)


# --- Absperrbänder ----------------------------------------------------------

BAND = (160, 100)
BANDECKE = (24, 32)


def flaeche(ecken, material):
    netz = bpy.data.meshes.new("Fläche")
    netz.from_pydata(ecken, [], [(3, 2, 1, 0)])
    netz.materials.append(material)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("Fläche", netz))


def gewebt(material):
    """Feine Noppen, sonst sieht der Teppich aus wie Pappe."""
    n, v = material.node_tree.nodes, material.node_tree.links
    noppen, rausch, hell, e = n.new("ShaderNodeTexChecker"), n.new("ShaderNodeTexNoise"), n.new("ShaderNodeMix"), n["Principled BSDF"].inputs
    lage = n.new("ShaderNodeNewGeometry")
    noppen.inputs["Scale"].default_value = 7
    rausch.inputs["Scale"].default_value = 9
    grund = e["Base Color"].default_value[:]
    noppen.inputs["Color1"].default_value = (*(k * 0.86 for k in grund[:3]), 1)
    noppen.inputs["Color2"].default_value = (*(min(1, k * 1.14) for k in grund[:3]), 1)
    hell.data_type, hell.blend_type = "RGBA", "OVERLAY"
    hell.inputs["Factor"].default_value = 0.35
    for ziel in (noppen, rausch):
        v.new(lage.outputs["Position"], ziel.inputs["Vector"])
    v.new(noppen.outputs["Color"], hell.inputs[6])
    v.new(rausch.outputs["Fac"], hell.inputs[7])
    v.new(hell.outputs[2], e["Base Color"])
    return material


def bahnreihe(x, y, luecke, mit_reihe, s):
    def ort(quer, tief):
        return x + quer - SCHRAEGE * tief, y + tief

    def pfosten(quer, tief):
        g = gruppe(*ort(quer, tief))
        walze(s["fuss"], (0, 0, 1), 5.4, 2, g)
        kugel(s["fuss"], (0, 0, 1.8), (4.2, 4.2, 1.6), g)
        walze(s["stange"], (0, 0, 14), 1.35, 25, g)
        walze(s["kopf"], (0, 0, 24), 2.3, 7, g)
        kugel(s["stange"], (0, 0, 27.6), (2.3, 2.3, 1.3), g)

    def gurt(a, b):
        va, vb = welt(*ort(*a), 24), welt(*ort(*b), 24)
        weg = vb - va
        o = quader(s["gurt"], (0, 0, 0), (weg.length * EINHEIT - 4, 0.7, 4.6), None, 0.25, (0, 0, math.atan2(weg.y, weg.x)))
        o.location = (va + vb) / 2
        n = quader(s["naht"], (0, 0, 0), (weg.length * EINHEIT - 4, 0.9, 0.8), None, 0.1, (0, 0, math.atan2(weg.y, weg.x)))
        n.location = (va + vb) / 2

    if mit_reihe:
        ecken = [welt(*ort(q, t), 0.35) for q, t in ((0, -0.3), (BREITE, -0.3), (BREITE, REIHE + 0.3), (0, REIHE + 0.3))]
        flaeche(ecken, s["laeufer"])
        for rand in (5, BREITE - 7.2):
            flaeche([welt(*ort(q, t), 0.45) for q, t in ((rand, -0.3), (rand + 2.2, -0.3), (rand + 2.2, REIHE + 0.3), (rand, REIHE + 0.3))], s["borte"])
        gurt((0, 0), (0, REIHE))
        gurt((BREITE, 0), (BREITE, REIHE))
    von, bis = luecke
    for a, b in ((0, von), (bis, BREITE)):
        if b > a:
            gurt((a, 0), (b, 0))
    for quer in {0, von, bis, BREITE}:
        pfosten(quer, 0)


def gedaempft(hexwert):
    """Dunkler Teppichton der Bahnfarbe, damit die Figuren davor leuchten."""
    return sum(int((hexwert >> k & 0xFF) ** 1.35 / 255 ** 0.35 * 0.44 + 10) << k for k in (16, 8, 0))


def baender(ziel, proben):
    neu(umgebung=0.8)
    schattenboden()
    messing = {"fuss": stoff("Fuß", 0x9A7843, 0.3, metall=0.9), "stange": stoff("Stange", 0xE6BE78, 0.2, metall=0.95), "kopf": stoff("Kopf", 0xC79C55, 0.25, metall=0.9)}
    luecken = [(0, DURCHGANG), (BREITE - DURCHGANG, BREITE), (0, DURCHGANG)]
    for bahn, wert in enumerate(BAHNEN):
        s = messing | {"gurt": stoff("Gurt", dunkler(wert, 0.92), 0.5), "naht": stoff("Naht", 0xFFFFFF, 0.6), "borte": stoff("Borte", wert, 0.9),
                       "laeufer": gewebt(stoff("Läufer", gedaempft(wert), 0.95, samt=0.3))}
        for i, luecke in enumerate(luecken):
            bahnreihe(i * BAND[0] + BANDECKE[0], bahn * BAND[1] + BANDECKE[1], luecke, i < 2, s)
    rendere(ziel / "baender.png", 3 * BAND[0], len(BAHNEN) * BAND[1], 3, proben)
    saeume(ziel / "baender.png", *BAND)


# --- Schilder ---------------------------------------------------------------

SCHILD = (156, 84)
SCHILDFUSS = (78, 74)


def schilder(ziel, proben):
    """Sieben Anzeigetafeln für die Bahnen, links das Feld für die Zahl. Danach das Wandschild der Schalter. Die Schrift setzt die App."""
    neu(strahl=(0.12, 0.27, -1))
    schattenboden()
    s = {"glas": stoff("Glas", 0x0D1119, 0.7), "rahmen": stoff("Rahmen", 0xD9B271, 0.28, metall=0.9), "gehaeuse": stoff("Gehäuse", 0x3A414D, 0.35, metall=0.6)}
    for i, wert in enumerate(BAHNEN):
        g = gruppe(i % 4 * SCHILD[0] + SCHILDFUSS[0], i // 4 * SCHILD[1] + SCHILDFUSS[1])
        for seite in (-1, 1):
            walze(s["rahmen"], (seite * 48, 3, 1), 6, 2, g)
            walze(s["rahmen"], (seite * 48, 3, 4), 1.8, 7, g)
        t = gelenk((0, 0, 4), (-math.radians(24), 0, 0), g)
        quader(s["gehaeuse"], (0, 1.6, 31.5), (142, 4, 63), t, 1.9)
        quader(s["glas"], (22.4, -0.6, 31.5), (93.6, 2.4, 59), t, 1.1)
        quader(stoff(f"Bahn{i}", wert, 0.4, lack=0.4), (-47, -1, 31.5), (43.6, 3.2, 59), t, 1.4)
    g = gruppe(3 * SCHILD[0] + SCHILDFUSS[0], SCHILD[1] + SCHILDFUSS[1])
    t = gelenk((0, 0, 0), (-math.radians(24), 0, 0), g)
    for teil in (quader(s["rahmen"], (0, 1.6, 15), (92, 3, 29), t, 2.4), quader(s["glas"], (0, -0.6, 15), (89, 2.6, 26), t, 2.3)):
        # Hängt an der Wand, also ohne Schatten auf dem Boden.
        teil.visible_shadow = False
    rendere(ziel / "schilder.png", 4 * SCHILD[0], 2 * SCHILD[1], 3, proben)
    saeume(ziel / "schilder.png", *SCHILD, rand=5)


if __name__ == "__main__":
    argumente = sys.argv[sys.argv.index("--") + 1:]
    alle = {"schalter": schalter, "tor": tor, "baender": baender, "schilder": schilder}
    for name in argumente[2:] or alle:
        alle[name](Path(argumente[0]), int(argumente[1]))
