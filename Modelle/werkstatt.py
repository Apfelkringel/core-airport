"""Kamera, Licht und Grundformen für alle Modelle.

Maße sind Punkte der Halle: x nach rechts, y wie auf dem Bildschirm nach unten auf dem Boden, z nach oben.
Die Kamera blickt ohne Fluchtpunkt schräg von oben, deshalb passt jedes Bild an jede Stelle der Halle.
"""
import math
import bpy
import numpy
from mathutils import Euler, Vector

BLICK = math.radians(35)
TIEFE, HOEHE = math.sin(BLICK), math.cos(BLICK)
EINHEIT = 10.0


def welt(x, y, z=0.0):
    """Bodenpunkt, der im Bild bei (x, y) erscheint, um z angehoben."""
    return Vector((x, -y / TIEFE, z)) / EINHEIT


def neu(licht=1.0, umgebung=0.72, strahl=(0.45, 0.5, -1)):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    szene = bpy.context.scene
    geraete = bpy.context.preferences.addons["cycles"].preferences
    geraete.compute_device_type = "METAL"
    geraete.get_devices()
    for geraet in geraete.devices:
        geraet.use = geraet.type == "METAL"
    szene.render.engine = "CYCLES"
    szene.cycles.device = "GPU"
    szene.cycles.use_denoising = True
    szene.view_settings.view_transform = "Standard"
    szene.world = bpy.data.worlds.new("Himmel")
    szene.world.use_nodes = True
    grund = szene.world.node_tree.nodes["Background"]
    grund.inputs["Color"].default_value = (0.93, 0.96, 1, 1)
    grund.inputs["Strength"].default_value = umgebung
    sonne = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    sonne.data.energy = 1.75 * licht
    sonne.data.angle = math.radians(12)
    sonne.data.color = (1, 0.96, 0.9)
    sonne.rotation_euler = Vector(strahl).to_track_quat("-Z", "Y").to_euler()
    szene.collection.objects.link(sonne)
    return szene


def rendere(pfad, breite, hoehe, schaerfe=3, proben=96, durchsichtig=True, links=0.0, oben=0.0):
    szene = bpy.context.scene
    kamera = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    kamera.data.type = "ORTHO"
    kamera.data.ortho_scale = max(breite, hoehe) / EINHEIT
    kamera.data.clip_end = 2000
    kamera.location = welt(links + breite / 2, oben + hoehe / 2) + Vector((0, -math.cos(BLICK), math.sin(BLICK))) * 500
    kamera.rotation_euler = Euler((math.pi / 2 - BLICK, 0, 0))
    szene.collection.objects.link(kamera)
    szene.camera = kamera
    szene.render.resolution_x, szene.render.resolution_y = round(breite * schaerfe), round(hoehe * schaerfe)
    szene.render.film_transparent = durchsichtig
    szene.render.image_settings.color_mode = "RGBA" if durchsichtig else "RGB"
    szene.cycles.samples = proben
    szene.render.filepath = str(pfad)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(kamera)


def saeume(pfad, breite, hoehe, rand=4, schaerfe=3):
    """Blendet jede Zelle zum Rand hin aus und nimmt den Schatten weg, den die Nachbarzellen überall hinterlassen.

    Sonst stünde jede Figur in der Halle in einem blassen Kasten.
    """
    rest = 0.11
    bild = bpy.data.images.load(str(pfad))
    werte = numpy.empty(len(bild.pixels), numpy.float32)
    bild.pixels.foreach_get(werte)
    feld = werte.reshape(bild.size[1], bild.size[0], 4)

    def rampe(laenge, zelle):
        stelle = (numpy.arange(laenge) + 0.5) / schaerfe % zelle
        return numpy.clip(numpy.minimum(stelle, zelle - stelle) / rand, 0, 1)

    feld[..., 3] *= rampe(bild.size[1], hoehe)[:, None] * rampe(bild.size[0], breite)
    feld[..., 3] = numpy.clip((feld[..., 3] - rest) / (1 - rest), 0, 1)
    bild.pixels.foreach_set(werte)
    bild.save()


def farbe(hexwert):
    def linear(k):
        k /= 255
        return k / 12.92 if k <= 0.04045 else ((k + 0.055) / 1.055) ** 2.4
    return tuple(linear(hexwert >> s & 0xFF) for s in (16, 8, 0)) + (1,)


def stoff(name, hexwert, rau=0.6, metall=0.0, leuchten=0.0, samt=0.0, lack=0.0, deckung=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    e = m.node_tree.nodes["Principled BSDF"].inputs
    e["Base Color"].default_value = farbe(hexwert)
    e["Roughness"].default_value = rau
    e["Metallic"].default_value = metall
    e["Sheen Weight"].default_value = samt
    e["Coat Weight"].default_value = lack
    e["Alpha"].default_value = deckung
    if leuchten:
        e["Emission Color"].default_value = farbe(hexwert)
        e["Emission Strength"].default_value = leuchten
    return m


def male_um(material, hexwert):
    material.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = farbe(hexwert)


def _objekt(netz, material, ort, drehung, groesse, eltern):
    o = bpy.data.objects.new(netz.name, netz)
    if material:
        if not netz.materials:
            netz.materials.append(None)
        o.material_slots[0].link = "OBJECT"
        o.material_slots[0].material = material
    o.location = Vector(ort) / EINHEIT
    o.rotation_euler = Euler(drehung)
    o.scale = Vector(groesse) / EINHEIT
    o.parent = eltern
    bpy.context.scene.collection.objects.link(o)
    return o


def gruppe(x, y, z=0.0, drehung=0.0, eltern=None):
    """Bezugspunkt am Boden bei (x, y). Teile darin messen y nach hinten."""
    g = bpy.data.objects.new("Gruppe", None)
    g.location = welt(x, y, z)
    g.rotation_euler = Euler((0, 0, drehung))
    g.parent = eltern
    bpy.context.scene.collection.objects.link(g)
    return g


def gelenk(ort, drehung, eltern):
    g = bpy.data.objects.new("Gelenk", None)
    g.location = Vector(ort) / EINHEIT
    g.rotation_euler = Euler(drehung)
    g.parent = eltern
    bpy.context.scene.collection.objects.link(g)
    return g


def _netz(name, erzeuge):
    if name in bpy.data.meshes:
        return bpy.data.meshes[name]
    erzeuge()
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    netz = o.data
    netz.name = name
    bpy.data.objects.remove(o)
    return netz


def kugel(material, ort, radius, eltern, drehung=(0, 0, 0)):
    netz = _netz("Kugel", lambda: bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24))
    r = (radius,) * 3 if isinstance(radius, (int, float)) else radius
    return _objekt(netz, material, ort, drehung, r, eltern)


def walze(material, ort, radius, laenge, eltern, drehung=(0, 0, 0), oben=1.0):
    """Zylinder mit gebrochenen Kanten, `oben` verjüngt das obere Ende."""
    def erzeuge():
        bpy.ops.mesh.primitive_cone_add(vertices=48, radius1=1, radius2=oben, depth=1)
    netz = _netz(f"Walze{oben}", erzeuge)
    o = _objekt(netz, material, ort, drehung, (radius, radius, laenge), eltern)
    kanten(o, 0.6)
    return o


def kanten(o, breite, stufen=3):
    """Rundet Kanten. Die Skalierung wird vorher eingerechnet, damit die Rundung überall gleich ist."""
    groesse = o.scale.copy()
    o.data = o.data.copy()
    o.data.transform(__import__("mathutils").Matrix.Diagonal((*groesse, 1)))
    o.scale = (1, 1, 1)
    m = o.modifiers.new("Rundung", "BEVEL")
    m.width = breite / EINHEIT
    m.segments = stufen
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(40)
    m.harden_normals = False


def quader(material, ort, groesse, eltern, rund=1.0, drehung=(0, 0, 0)):
    netz = _netz("Quader", lambda: bpy.ops.mesh.primitive_cube_add(size=1))
    o = _objekt(netz, material, ort, drehung, groesse, eltern)
    kanten(o, min(rund, min(groesse) * 0.49), 4)
    return o


def kapsel(material, von, bis, radius, eltern, radius2=None):
    """Weiche Röhre zwischen zwei Punkten."""
    k = bpy.data.curves.new("Kapsel", "CURVE")
    k.dimensions = "3D"
    k.bevel_depth = 1 / EINHEIT
    k.bevel_resolution = 8
    k.use_fill_caps = True
    s = k.splines.new("POLY")
    s.points.add(1)
    a, b = Vector(von) / EINHEIT, Vector(bis) / EINHEIT
    r2 = radius if radius2 is None else radius2
    for p, w, r in ((s.points[0], a, radius), (s.points[1], b, r2)):
        p.co = (*w, 1)
        p.radius = r
    o = bpy.data.objects.new("Kapsel", k)
    k.materials.append(material)
    o.parent = eltern
    bpy.context.scene.collection.objects.link(o)
    kugel(material, von, radius, eltern)
    kugel(material, bis, r2, eltern)
    return o


def rohr(material, punkte, radius, eltern, zyklisch=False):
    k = bpy.data.curves.new("Rohr", "CURVE")
    k.dimensions = "3D"
    k.bevel_depth = radius / EINHEIT
    k.bevel_resolution = 6
    k.use_fill_caps = True
    s = k.splines.new("NURBS")
    s.points.add(len(punkte) - 1)
    for p, w in zip(s.points, punkte):
        p.co = (*(Vector(w) / EINHEIT), 1)
    s.use_endpoint_u = not zyklisch
    s.use_cyclic_u = zyklisch
    s.order_u = 3
    k.materials.append(material)
    o = bpy.data.objects.new("Rohr", k)
    o.parent = eltern
    bpy.context.scene.collection.objects.link(o)
    return o


def schattenboden():
    bpy.ops.mesh.primitive_plane_add(size=1000)
    boden = bpy.context.object
    boden.is_shadow_catcher = True
    return boden
