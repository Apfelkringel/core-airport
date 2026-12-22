"""Wand mit Fensterfront und spiegelnder Boden, hell und dunkel, dazu das Vorfeld dahinter. Alles bei Tag, am Abend und in der Nacht."""
import math
import random
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy
import numpy
from werkstatt import *

# Wie in Hallenplan.swift.
WAND = 190
LINKS, OBEN, BREITE, HOEHE_BILD = -420, -200, 2040, 1100
FENSTER = 170
# Oben und unten an der Fensterfront, wie in Einrichtung.swift.
OBERKANTE, UNTERKANTE = -98, 98


def knoten(m, art, **werte):
    k = m.node_tree.nodes.new(art)
    for name, wert in werte.items():
        setattr(k, name, wert)
    return k


def bodenstoff(tag):
    """Polierter Terrazzo in großen Platten. Die Messingfugen laufen schräg wie die Bahnen."""
    m = stoff("Boden", 0xE4DDD2 if tag else 0x2C3547, 0.16)
    n, v = m.node_tree.nodes, m.node_tree.links
    e = n["Principled BSDF"].inputs
    e["IOR"].default_value = 1.6
    lage = knoten(m, "ShaderNodeNewGeometry")
    trenne = knoten(m, "ShaderNodeSeparateXYZ")
    v.new(lage.outputs["Position"], trenne.inputs[0])

    def rechne(art, a, b=None, c=None):
        k = knoten(m, "ShaderNodeMath", operation=art)
        for i, w in enumerate((a, b, c)):
            if w is None:
                continue
            if isinstance(w, (int, float)):
                k.inputs[i].default_value = w
            else:
                v.new(w, k.inputs[i])
        return k.outputs[0]

    def mische(wieviel, unten, oben):
        k = knoten(m, "ShaderNodeMix", data_type="RGBA")
        v.new(wieviel, k.inputs["Factor"])
        for stelle, w in ((6, unten), (7, oben)):
            if isinstance(w, tuple):
                k.inputs[stelle].default_value = w
            else:
                v.new(w, k.inputs[stelle])
        return k.outputs[2]

    tief = rechne("MULTIPLY", trenne.outputs["Y"], -TIEFE * EINHEIT)
    quer = rechne("MULTIPLY_ADD", trenne.outputs["X"], EINHEIT, rechne("MULTIPLY", rechne("SUBTRACT", tief, WAND), 0.2))
    a, b = rechne("DIVIDE", rechne("SUBTRACT", tief, WAND), 108.0), rechne("DIVIDE", rechne("SUBTRACT", quer, 128 + 41 - 26.0), 156.0)
    abstand = [rechne("MULTIPLY", rechne("PINGPONG", w, 0.5), g) for w, g in ((a, 108.0), (b, 156.0))]
    fuge = rechne("LESS_THAN", rechne("MINIMUM", *abstand), 0.5)

    # Steinchen: je Voronoi-Zelle eines, verschieden groß und verschieden getönt.
    ton = farbe(0xE4DDD2 if tag else 0x2C3547)
    bunt = (0xB9A58C, 0x8F9AA8, 0xC98F6E, 0xF7F4EE) if tag else (0x56637C, 0x1B2230, 0x8A7257, 0x6F7F9C)
    grund = ton
    for lauf, (hexwert, dichte) in enumerate(zip(bunt, (2.1, 2.9, 1.7, 3.3))):
        zelle = knoten(m, "ShaderNodeTexVoronoi")
        zelle.inputs["Scale"].default_value = dichte
        versatz = knoten(m, "ShaderNodeVectorMath", operation="ADD")
        versatz.inputs[1].default_value = (lauf * 17.3, lauf * 5.1, 0)
        v.new(lage.outputs["Position"], versatz.inputs[0])
        v.new(versatz.outputs[0], zelle.inputs["Vector"])
        zufall = knoten(m, "ShaderNodeSeparateColor")
        v.new(zelle.outputs["Color"], zufall.inputs[0])
        da = rechne("LESS_THAN", zelle.outputs["Distance"], rechne("MULTIPLY", rechne("SUBTRACT", zufall.outputs[0], 0.45), 0.52))
        grund = mische(rechne("MULTIPLY", da, 0.62 if tag else 0.7), grund, farbe(hexwert))
    platte = knoten(m, "ShaderNodeTexWhiteNoise", noise_dimensions="2D")
    lege = knoten(m, "ShaderNodeCombineXYZ")
    v.new(rechne("FLOOR", a), lege.inputs[0])
    v.new(rechne("FLOOR", b), lege.inputs[1])
    v.new(lege.outputs[0], platte.inputs["Vector"])
    grund = mische(rechne("MULTIPLY", platte.outputs["Value"], 0.1), grund, (0, 0, 0, 1))
    v.new(mische(fuge, grund, farbe(0xB98F4E if tag else 0x75603F)), e["Base Color"])
    v.new(rechne("MULTIPLY", fuge, 0.85), e["Metallic"])
    wolken = knoten(m, "ShaderNodeTexNoise")
    wolken.inputs["Scale"].default_value = 0.5
    v.new(rechne("ADD", rechne("MULTIPLY_ADD", wolken.outputs[0], 0.1, 0.07), rechne("MULTIPLY", fuge, 0.2)), e["Roughness"])
    return m


def pflanze(x, y, groesse, s, saat):
    """Topfpflanze mit überhängenden Blättern."""
    wuerfel = random.Random(saat)
    g = gruppe(x, y)
    g.scale = (groesse,) * 3
    walze(s["topf"], (0, 0, 15), 17, 30, g, oben=1.18)
    walze(s["erde"], (0, 0, 30), 18, 1.6, g)
    for i in range(46):
        winkel, hoch = i * 2.39996 + wuerfel.uniform(-0.3, 0.3), i / 45
        neigung = 1.25 - hoch * 1.05 + wuerfel.uniform(-0.12, 0.12)
        halm = gelenk((0, 0, 30 + hoch * 10), (0, 0, winkel), g)
        lang = 34 + 34 * hoch * wuerfel.uniform(0.75, 1.1)
        punkte = [(0, 0, 0)] + [(math.sin(neigung * t) * lang * t, 0, math.cos(neigung * t * 1.15) * lang * t) for t in (0.35, 0.7, 1)]
        rohr(s["halm"], punkte, 0.55, halm)
        ende = Vector(punkte[-1])
        blatt = gelenk(ende, (wuerfel.uniform(-0.4, 0.4), 0.35 + neigung, 0), halm)
        kugel(s[f"blatt{i % 3}"], (0, 0, 8), (6.8, 1.0, 13), blatt, (0, 0, math.pi / 2))


def bank(x, y, plaetze, s):
    g = gruppe(x, y)
    breit = plaetze * 27
    quader(s["metall"], (0, 0, 11), (breit + 6, 4, 3), g, 1)
    for seite in (-1, 1):
        quader(s["metall"], (seite * (breit / 2 - 8), 0, 5), (4, 22, 10), g, 1.6)
    for i in range(plaetze):
        mitte = (i - (plaetze - 1) / 2) * 27
        quader(s["leder"], (mitte, -2, 16), (24.5, 25, 6), g, 2.6)
        quader(s["leder"], (mitte, 12, 30), (24.5, 5.5, 26), g, 2.4, (-0.2, 0, 0))
        quader(s["naht"], (mitte, 8.7, 31), (19, 0.8, 1.2), g, 0.3, (-0.2, 0, 0))


# Die Sonne steht hinter der Fensterfront und wirft die Fenster auf den Boden, abends tief bis in die Bahnen.
VON_OBEN, MITTAGS, DURCH_DIE_FENSTER = (0.45, 0.5, -1), (0.3, -0.72, -0.8), (0.42, -1, -0.56)
INNENLICHT = {
    # Sonne: Stärke, Farbe, Richtung. Umgebung: Stärke, Farbe. Deckenlicht: über den Schaltern, über den Bahnen.
    ("hell", "tag"): (1.25, (1, 0.9, 0.72), MITTAGS, 0.9, (0.97, 0.97, 1), 420, 1000),
    ("hell", "abend"): (2.9, (1, 0.6, 0.24), DURCH_DIE_FENSTER, 0.52, (0.95, 0.86, 0.96), 900, 1200),
    ("hell", "nacht"): (0, (1, 1, 1), VON_OBEN, 0.24, (0.5, 0.62, 1), 2200, 1900),
    ("dunkel", "tag"): (1.9, (1, 0.88, 0.7), MITTAGS, 0.42, (0.6, 0.72, 1), 2400, 2600),
    ("dunkel", "abend"): (4.2, (1, 0.5, 0.18), DURCH_DIE_FENSTER, 0.26, (0.66, 0.58, 1), 2200, 2200),
    ("dunkel", "nacht"): (0, (1, 1, 1), VON_OBEN, 0.2, (0.42, 0.56, 1), 2900, 4200),
}


def halle(art, stimmung, ziel, proben, schaerfe):
    tag = art == "hell"
    staerke, ton, richtung, umgebung, umgebungston, decke, bahnlicht = INNENLICHT[art, stimmung]
    szene = neu(licht=staerke, umgebung=umgebung, strahl=richtung)
    szene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (*umgebungston, 1)
    bpy.data.lights["Sonne"].color = ton
    bpy.data.lights["Sonne"].angle = math.radians(12 if richtung == VON_OBEN else 2.5)
    s = {"wand": stoff("Wand", 0x6E4A30 if tag else 0x35251C, 0.8), "sockel": stoff("Sockel", 0xB98F4E if tag else 0x8A6A3E, 0.3, metall=0.8),
         "holz": stoff("Paneel", 0xD9AE7C if tag else 0x9A7048, 0.42, lack=0.3), "rahmen": stoff("Rahmen", 0x2B313B if tag else 0x171B22, 0.3, metall=0.6),
         "topf": stoff("Topf", 0xF1EDE6 if tag else 0x8792A6, 0.35, lack=0.4), "erde": stoff("Erde", 0x3A2A20, 0.95), "halm": stoff("Halm", 0x5C7A3C, 0.6),
         "blatt0": stoff("Blatt0", 0x3E8E4F, 0.38, lack=0.3), "blatt1": stoff("Blatt1", 0x2F7743, 0.38, lack=0.3), "blatt2": stoff("Blatt2", 0x66AB58, 0.38, lack=0.3),
         "metall": stoff("Gestell", 0xB9C0C9, 0.25, metall=0.9), "leder": stoff("Leder", 0x27507F if tag else 0x3E6BA6, 0.4, lack=0.25), "naht": stoff("Naht", 0xE9C98C, 0.5),
         "linie": stoff("Wartelinie", 0xF2B632, 0.35),
         "licht": stoff("Lichtband", 0xFFF1D6, 0.5, leuchten=1.6 if tag else 2.4)}
    mitte = LINKS + BREITE / 2

    def z(bild_y):
        """Höhe an der Wand, die im Bild bei `bild_y` erscheint."""
        return (WAND - bild_y) / HOEHE

    def wandteil(material, x, breite, oben, unten, dicke=4, vor=0.0, rund=0.8):
        g = gruppe(x, WAND)
        return quader(material, (0, dicke / 2 - vor, (z(oben) + z(unten)) / 2), (breite, dicke, z(oben) - z(unten)), g, rund)

    bpy.ops.mesh.primitive_plane_add(size=1)
    boden = bpy.context.object
    boden.scale = (400, 200, 1)
    boden.location = welt(mitte, WAND) + Vector((0, -100, 0))
    boden.data.materials.append(bodenstoff(tag))

    oberkante, unterkante = OBERKANTE, UNTERKANTE
    wandteil(s["wand"], mitte, 3200, unterkante, WAND)
    wandteil(s["wand"], mitte, 3200, -2400, oberkante)
    for i in range(round(BREITE / 7.5)):
        wandteil(s["holz"], LINKS + i * 7.5, 5, unterkante + 8, WAND - 6, 5, 4, 0.9)
    wandteil(s["holz"], mitte, 3200, unterkante - 1, unterkante + 9, 7, 5)
    wandteil(s["sockel"], mitte, 3200, WAND - 9, WAND, 6, 3)
    wandteil(s["rahmen"], mitte, 3200, oberkante - 6, oberkante + 1, 8, 5)
    wandteil(s["licht"], mitte, 3200, oberkante - 14, oberkante - 9, 6, 4).visible_glossy = False
    for i in range(-14, 15):
        x = 600 + i * FENSTER
        wandteil(s["rahmen"], x, 6, oberkante, unterkante, 8, 3)
        wandteil(s["rahmen"], x + FENSTER / 2, 1.6, oberkante, unterkante, 3)

    # Wer dran ist, steht hinter der Linie, der Nächste davor.
    quader(s["linie"], (0, 0, 0.02), (1070, 2.6 / TIEFE, 0.1), gruppe(595, 268), 0.02)
    # Neben den Wegen, siehe Hallenplan.swift.
    for n, (x, y, groesse) in enumerate(((-26, 246, 1.0), (-96, 262, 0.8), (1216, 246, 1.0), (1286, 262, 0.8), (-60, 640, 0.95), (1246, 640, 0.95), (-330, 300, 1), (1520, 300, 1))):
        pflanze(x, y, groesse, s, n)
    for x, y in ((1262, 400), (1262, 480), (-150, 400), (-150, 480), (-190, 560), (1420, 400), (1420, 480)):
        bank(x, y, 3, s)

    # Warmes Licht streicht unter der Fensterbank über das Holz.
    streif = bpy.data.lights.new("Streiflicht", "AREA")
    streif.energy, streif.color, streif.shape = (900 if tag else 1500), (1, 0.78, 0.5), "RECTANGLE"
    streif.size, streif.size_y = 204, 0.8
    o = bpy.data.objects.new("Streiflicht", streif)
    o.location = welt(mitte, WAND, z(unterkante + 9)) + Vector((0, -1.1, 0))
    o.rotation_euler = Euler((-0.35, 0, 0))
    szene.collection.objects.link(o)

    # Warmes Deckenlicht: ein Streifen über den Schaltern, je eine Lampe über jeder Bahn.
    lampen = [(600 + k * 200, WAND + 60, decke, 12, 3) for k in range(-6, 7)]
    lampen += [(180 - 0.2 * (y - 396) + k * 156, y, bahnlicht, 9, 9) for k in range(-4, 12) for y in (470, 690, 910)]
    for x, y, watt, breit, tief in lampen:
        flaeche = bpy.data.lights.new("Decke", "AREA")
        flaeche.energy = watt
        flaeche.color = (1, 0.9, 0.74) if stimmung == "tag" else (1, 0.8, 0.55)
        flaeche.shape = "RECTANGLE"
        flaeche.size, flaeche.size_y = breit, tief
        flaeche.spread = math.radians(110)
        o = bpy.data.objects.new("Decke", flaeche)
        o.location = welt(x, y, 330)
        o.visible_glossy = False
        szene.collection.objects.link(o)

    pfad = ziel / f"halle-{art}-{stimmung}.png"
    rendere(pfad, BREITE, HOEHE_BILD, schaerfe, proben, False, LINKS, OBEN)
    rand_auslaufen(pfad)


STIMMUNGEN = {
    # Sonne: Stärke, Farbe, Richtung. Himmel: Stärke, Farbe. Lampen: Stärke.
    "tag": (1.55, (1, 0.93, 0.8), (0.55, 0.3, -1), 0.55, (0.8, 0.9, 1), 0),
    "abend": (2.5, (1, 0.47, 0.18), (1, 0.28, -0.42), 0.4, (0.66, 0.56, 0.95), 2600),
    "nacht": (0.1, (0.6, 0.72, 1), (0.4, 0.5, -1), 0.2, (0.34, 0.48, 1), 14000),
}


def vorfeld(stimmung, ziel, proben, schaerfe):
    """Alles hinter der Scheibe. Es liegt gleich hoch wie der Hallenboden, sonst sähe man unter die Flugzeuge."""
    staerke, ton, richtung, himmel, himmelston, lampen = STIMMUNGEN[stimmung]
    szene = neu(licht=staerke, umgebung=himmel, strahl=richtung)
    szene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (*himmelston, 1)
    bpy.data.lights["Sonne"].color = ton
    bpy.data.lights["Sonne"].angle = math.radians(4)
    an = lampen > 0
    s = {"beton": stoff("Beton", 0xA9ADB0, 0.8), "platte": stoff("Platte", 0x9B9FA4, 0.8), "asphalt": stoff("Asphalt", 0x3A414B, 0.85),
         "gelb": stoff("Linie", 0xF7C531, 0.6), "weiss": stoff("Markierung", 0xF4F6F8, 0.6),
         "gras": stoff("Gras", 0x74B356, 0.95), "wiese": stoff("Wiese", 0x5DA049, 0.95),
         "blau": stoff("Rollfeldlicht", 0x3F80FF, 0.4, leuchten=12 if an else 0.6), "warm": stoff("Randlicht", 0xFFE2A8, 0.4, leuchten=12 if an else 0.4),
         "rumpf": stoff("Bruecke", 0xDDE3E9, 0.45), "scheibe": stoff("Scheibe", 0x1B222C, 0.08, lack=1),
         "brueckenlicht": stoff("Brueckenlicht", 0xFFD995, 0.3, leuchten=5) if an else stoff("Brueckenglas", 0x2A3850, 0.15, lack=1),
         "metall": stoff("Metall", 0x8E98A5, 0.35, metall=0.6), "reifen": stoff("Reifen", 0x16181B, 0.8),
         "schlepper": stoff("Schlepper", 0xF4B52B, 0.4), "kegel": stoff("Kegel", 0xF0642C, 0.5),
         "tank": stoff("Tank", 0x4E8FD6, 0.35, lack=0.5), "kerosin": stoff("Kabine", 0xE9EDF2, 0.35, lack=0.5)}
    koffer = [stoff(f"Koffer{i}", f, 0.4) for i, f in enumerate((0x2F7DE8, 0xD8492F, 0xC79A6B, 0x3BA36B))]
    mitte = LINKS + BREITE / 2

    def streifen(material, x, y, breite, tiefe, hoch=0.3, dreh=0.0):
        quader(material, (0, 0, hoch), (breite, tiefe / TIEFE, 0.4), gruppe(x, y, 0, dreh), 0.05)

    streifen(s["gras"], mitte, -80, 3200, 460, -0.4)
    streifen(s["beton"], mitte, 52, 3200, 118, 0)
    # Betonplatten, abwechselnd getönt.
    for i in range(-14, 34):
        for j in range(3):
            if (i + j) % 2:
                streifen(s["platte"], i * 52 - 6, 13 + j * 39, 51.4, 38.6, 0.06)
    # Rollbahn. Darauf fahren die Flugzeuge, siehe Flugzeug.swift.
    streifen(s["asphalt"], mitte, -24, 3200, 40, 0.1)
    for y in (-41, -7):
        streifen(s["weiss"], mitte, y, 3200, 0.9)
    for i in range(-22, 24):
        streifen(s["weiss"], 600 + i * 64, -24, 34, 1.3)
    for i in range(-40, 42):
        for y in (-45, -3):
            kugel(s["warm"], (0, 0, 1.6), 1.35, gruppe(600 + i * 38, y))
    streifen(s["wiese"], mitte, -57, 3200, 8, 0)
    # Dahinter der Rollweg mit blauen Lichtern.
    streifen(s["asphalt"], mitte, -82, 3200, 22, 0.1)
    streifen(s["gelb"], mitte, -82, 3200, 1.1)
    for i in range(-32, 34):
        kugel(s["blau"], (0, 0, 1.8), 1.5, gruppe(600 + i * 47, -69))

    def lampe(x, y, hoch, staerke, farbton=(1, 0.86, 0.62), weit=74):
        if not an:
            return
        licht = bpy.data.lights.new("Flutlicht", "SPOT")
        licht.energy, licht.color = staerke, farbton
        licht.spot_size, licht.spot_blend = math.radians(weit), 0.9
        licht.shadow_soft_size = 0.6
        o = bpy.data.objects.new("Flutlicht", licht)
        o.location = welt(x, y, hoch)
        szene.collection.objects.link(o)

    # Hier parken die Flugzeuge der Bahnen, siehe flugzeuge.py. Ihre Mitten stehen auch in Flugzeug.swift.
    for i in range(-3, 10):
        x = 180 + i * 156
        streifen(s["gelb"], x, 42, 1.8, 76)
        streifen(s["gelb"], x, 80, 16, 1.6)
        for seite in (-1, 1):
            streifen(s["weiss"], x + seite * 66, 48, 1, 66)
        # Fluggastbrücke bis an die Tür links hinter der Nase.
        von, bis = (x - 40, 106), (x - 14, 72)
        laenge = math.hypot(bis[0] - von[0], (bis[1] - von[1]) / TIEFE)
        g = gruppe((von[0] + bis[0]) / 2, (von[1] + bis[1]) / 2, 0, math.atan2((von[1] - bis[1]) / TIEFE, bis[0] - von[0]))
        quader(s["rumpf"], (0, 0, 16), (laenge, 10, 10), g, 1.2)
        quader(s["brueckenlicht"], (0, -5.1, 17.5), (laenge * 0.86, 0.5, 3.4), g, 0.2)
        quader(s["metall"], (laenge / 2 - 7, 0, 6), (2.4, 6, 12), g, 0.4)
        quader(s["rumpf"], (laenge / 2 + 1, 0, 16), (9, 13, 12), g, 1.6)
        for rad in (-3, 3):
            walze(s["reifen"], (laenge / 2 - 7, rad, 2), 2, 2, g, (math.pi / 2, 0, 0))
        # Zwischen zwei Ständen wird be- und entladen oder getankt.
        g = gruppe(x + 78, 30 + (i % 3) * 14, 0, 0.12 * (i % 3 - 1))
        if i % 3 == 0:
            walze(s["tank"], (6, 0, 9), 5.4, 30, g, (0, math.pi / 2, 0))
            quader(s["kerosin"], (-15, 0, 7.5), (9, 10, 11), g, 1.6)
            quader(s["scheibe"], (-18.4, 0, 9.5), (3, 8.6, 4.4), g, 0.8)
            for rad in (-14, 2, 14):
                for seite in (-4.5, 4.5):
                    walze(s["reifen"], (rad, seite, 2.4), 2.4, 2, g, (math.pi / 2, 0, 0))
        else:
            quader(s["schlepper"], (-22, 0, 5), (14, 9, 6), g, 1.4)
            quader(s["scheibe"], (-24, 0, 9.5), (6, 7.6, 4.5), g, 1)
            for wagen in range(1 + i % 3):
                quader(s["metall"], (-4 + wagen * 17, 0, 3.6), (14.5, 9, 1.6), g, 0.4)
                for k in range(3):
                    quader(koffer[(i + k + wagen) % 4], (-8.6 + wagen * 17 + k * 4.6, -0.8 + k % 2 * 2.4, 6.8 + k % 2), (3.9, 6, 5 + k % 2 * 2), g, 0.7)
        for k in (-1, 1):
            walze(s["kegel"], (0, 0, 2.6), 1.9, 5.2, gruppe(x + k * 55, 12), oben=0.15)
        lampe(x, 62, 190, lampen)
        lampe(x + 78, 100, 60, lampen * 0.18, (1, 0.8, 0.5), 120)

    pfad = ziel / f"vorfeld-{stimmung}.png"
    rendere(pfad, BREITE, UNTERKANTE - OBERKANTE, schaerfe, proben, False, LINKS, OBERKANTE)


def rand_auslaufen(pfad):
    """Am Bildrand geht der Boden in eine einzige Farbe über. Damit füllt die App jedes Fensterformat."""
    bild = bpy.data.images.load(str(pfad))
    b, h = bild.size
    p = numpy.empty(b * h * 4, dtype=numpy.float32)
    bild.pixels.foreach_get(p)
    p = p.reshape(h, b, 4)
    grund = numpy.median(p[int(h * 0.09):int(h * 0.14), :, :3].reshape(-1, 3), axis=0)
    unten = numpy.clip(numpy.arange(h) / (h * 0.09), 0, 1)
    unten = (unten * unten * (3 - 2 * unten))[:, None, None]
    p[:, :, :3] = p[:, :, :3] * unten + grund * (1 - unten)
    bild.pixels.foreach_set(p.ravel())
    bild.filepath_raw = str(pfad)
    bild.file_format = "PNG"
    bild.save()
    print("GRUND", pfad.name, "0x%02X%02X%02X" % tuple(int(round(k * 255)) for k in grund))


if __name__ == "__main__":
    argumente = sys.argv[sys.argv.index("--") + 1:]
    # „hell-abend:0.6“ rendert eine kleine Vorschau.
    for wunsch in argumente[2:] or (*("-".join(k) for k in INNENLICHT), *STIMMUNGEN):
        name, _, schaerfe = wunsch.partition(":")
        angaben = Path(argumente[0]), int(argumente[1])
        if name in STIMMUNGEN:
            vorfeld(name, *angaben, float(schaerfe or 2))
        else:
            halle(*name.split("-"), *angaben, float(schaerfe or 1.75))
