"""Builds assets/kit/previews/contact_structures_v1.png: every asset in meadow, flagships in candy, plus run scenes."""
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
sheet1 = render.contact_sheet(meadow, cols=8, cell=300, title="Splat and Tame - structures and hub v1 - meadow (2x5 stud player block for scale)")
flag = [n for n in names if n.startswith(("G_GateArch", "H_Portal", "H_Fountain", "H_EggShop", "O_OutpostHut", "H_PlazaTile_C", "B_Bridge_16_A",
                                          "O_UpgradeStand_1", "O_GliderPad", "O_EggAltar", "H_Leaderboard", "P_RebirthShrine", "P_GiftChest", "F_Fence_8_B", "O_Lantern_Post_A", "O_PaintChest_A"))]
candy = [(n, P.view(n, "candy", size=420)) for n in flag]
sheet2 = render.contact_sheet(candy, cols=8, cell=300, title="Candy palette")
sc = [P.scene("bridgeA", "meadow"), P.scene("bridgeC", "meadow"), P.scene("fence", "meadow")]
sheet3 = render.contact_sheet([(f"scene {i}", im) for i, im in enumerate(sc)], cols=3, cell=800, title="Modular run tests: bridges and fences snap end to end")
W = max(s.width for s in (sheet1, sheet2, sheet3))
H = sheet1.height + sheet2.height + sheet3.height
out = Image.new("RGB", (W, H), (24, 22, 48))
y = 0
for s in (sheet1, sheet2, sheet3):
    out.paste(s, (0, y)); y += s.height
out.save(os.path.join(ROOT, "assets/kit/previews/contact_structures_v1.png"))
print(len(names), out.size)
