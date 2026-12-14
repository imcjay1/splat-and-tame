"""Render the Paintbox mockups to PNG with headless Chromium (Playwright).
Usage: python3 tools/ui7/mock/render.py OUT_DIR --bg world.jpg --fonts fonts.css --pets PET_ICON_DIR [screen ...]
Phone frames are 844 x 390 design px rendered at 2x (1688 x 780); desktop frames are 1920 x 1080.
Fonts: Fredoka 700 stands in for FredokaOne and Nunito 900 for Builder Sans ExtraBold; Luckiest Guy is the real face.
The world backdrop and pet icons are passed in (pet renders come from the licensed pack and never enter the repo)."""
import argparse, os, pathlib
from playwright.sync_api import sync_playwright

HERE = pathlib.Path(__file__).resolve().parent
SCREENS = ["hud", "stage", "welcome", "skills", "pets", "shop", "toast", "locked"]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out"); ap.add_argument("--bg", required=True); ap.add_argument("--fonts", required=True)
    ap.add_argument("--pets", default=""); ap.add_argument("screens", nargs="*")
    a = ap.parse_args()
    html = (HERE / "mock.html").read_text().replace("FONTS_CSS", pathlib.Path(a.fonts).resolve().as_uri())
    page_path = HERE / "_mock_render.html"
    page_path.write_text(html)
    pets = pathlib.Path(a.pets).resolve().as_uri() + "/" if a.pets else ""
    bg = pathlib.Path(a.bg).resolve().as_uri()
    jobs = [(s, f, False) for s in (a.screens or SCREENS) for f in ("desktop", "phone")]
    if not a.screens:
        jobs += [("hud", "desktop", True), ("hud", "phone", True)]
    with sync_playwright() as p:
        b = p.chromium.launch()
        for screen, form, zones in jobs:
            vw, vh, dsf = (844, 390, 2) if form == "phone" else (1920, 1080, 1)
            pg = b.new_page(viewport={"width": vw, "height": vh}, device_scale_factor=dsf)
            pg.goto(f"{page_path.as_uri()}?screen={screen}&form={form}&bg={bg}&pets={pets}" + ("&zones=1" if zones else ""))
            pg.evaluate("document.fonts.ready")
            pg.wait_for_timeout(250)
            name = f"ui7_mock_{screen}{'_zones' if zones else ''}_{'phone' if form == 'phone' else 'pc'}.png"
            pg.screenshot(path=os.path.join(a.out, name))
            pg.close(); print(name)
        b.close()
    page_path.unlink()

if __name__ == "__main__":
    main()
