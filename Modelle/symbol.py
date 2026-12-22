"""App-Symbol: der Beamte am Schalter vor einer Kachel im Raster von macOS (824 von 1024 Punkten)."""
import math
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy
from werkstatt import *
from einrichtung import BEAMTE, schalterstoffe, theke


def kachel(material):
    halb, rund = 40.2, 18
    punkte = []
    for viertel, (mx, my) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(17):
            w = math.radians(90 * viertel + 90 * i / 16)
            punkte.append(((mx * (halb - rund) + math.cos(w) * rund) / EINHEIT, (my * (halb - rund) + math.sin(w) * rund) / EINHEIT, 0))
    netz = bpy.data.meshes.new("Kachel")
    netz.from_pydata(punkte, [], [tuple(range(len(punkte)))])
    netz.materials.append(material)
    o = bpy.data.objects.new("Kachel", netz)
    o.rotation_euler = Euler((math.pi / 2 - BLICK, 0, 0))
    # Senkrecht zum Blick und weit genug hinten, dass der Schalter davor steht.
    o.location = welt(50, 50) + Vector((0, math.cos(BLICK), -math.sin(BLICK))) * 7
    bpy.context.scene.collection.objects.link(o)


if __name__ == "__main__":
    argumente = sys.argv[sys.argv.index("--") + 1:]
    neu()
    kachel(stoff("Kachel", 0xFFC92E, 0.5))
    vorn = gruppe(50, 84.5)
    vorn.scale = (0.73,) * 3
    schalter = theke(0, 0, schalterstoffe(BEAMTE[0]), BEAMTE[0], arm=1)
    schalter.parent = vorn
    schalter.location = (0, 0, 0)
    rendere(Path(argumente[0]) / "symbol.png", 100, 100, 10.24, int(argumente[1]))
