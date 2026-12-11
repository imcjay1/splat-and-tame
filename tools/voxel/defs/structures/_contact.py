"""Builds assets/kit/previews/contact_structures_v2.png: every asset in meadow, flagships in candy, plus run scenes."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _preview as P
from PIL import Image
from voxkit import render

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
names = []
for d in P.discover():
    for a, params in P.kit.expand(d):
        names.append(a)
names.sort()
meadow = [(n, P.view(n, "meadow", size=420, label=None)) for n in names]
sheet1 = render.contact_sheet(meadow, cols=8, cell=300, title="Splat and Tame - structures and hub v2 - meadow (2x5 stud player block for scale)")
flag = [n for n in names if n.startswith(("H_Portal", "O_Windmill_A", "O_Barn_B", "O_KiteTower_A", "O_BeehiveTree", "G_WelcomeArch_A", "H_House_B", "O_ViewPlatform_A", "G_GateBarrier", "H_EggShop", "P_PenFence", "O_UpgradeStand_1", "G_GateArch", "H_Fountain", "H_NoticeBoard_B"))]
candy = [(n, P.view(n, "candy", size=420)) for n in flag]
sheet2 = render.contact_sheet(candy, cols=8, cell=300, title="Candy palette")
pal = []
for pn in ("meadow_b", "meadow_c", "meadow_d", "meadow_e"):
    for n in ("H_Portal_Meadow", "O_Barn_A", "H_House_A", "O_OutpostHut_A"):
        try:
            pal.append((n + " " + pn, P.view(n, pn, size=420)))
        except Exception as e:
            print("pal fail", n, pn, e)
sheet2b = render.contact_sheet(pal, cols=8, cell=300, title="Palettes meadow_b to meadow_e")
sc = [P.scene("bridgeA", "meadow"), P.scene("pier", "meadow"), P.scene("railing", "meadow"), P.scene("fence", "meadow")]
sheet3 = render.contact_sheet([(f"scene {i}", im) for i, im in enumerate(sc)], cols=4, cell=600, title="Modular run tests: bridges and fences snap end to end")
W = max(s.width for s in (sheet1, sheet2, sheet2b, sheet3))
H = sheet1.height + sheet2.height + sheet2b.height + sheet3.height
out = Image.new("RGB", (W, H), (24, 22, 48))
y = 0
for s in (sheet1, sheet2, sheet2b, sheet3):
    out.paste(s, (0, y)); y += s.height
out.save(os.path.join(ROOT, "assets/kit/previews/contact_structures_v2.png"))
print(len(names), out.size)
