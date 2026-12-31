# Icono washi de Kana: か en mincho (tinta sumi) sobre papel, con un sol/sello bermellón. Uso: icono.py <carpeta>
# Regenerar: python3 ios/scripts/icono.py ios/Sources/Assets.xcassets/AppIcon.appiconset (requiere Pillow).
import sys, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
FUENTE = "/System/Library/Fonts/ヒラギノ明朝 ProN.ttc"
N = 1024
def textura(im, fuerza):
    # grano de papel muy suave, determinista
    random.seed(7)
    ruido = Image.effect_noise((N, N), 18).filter(ImageFilter.GaussianBlur(1.2))
    return Image.blend(im, Image.merge("RGB", (ruido,) * 3), fuerza)
def icono(fondo, tinta, sello, papel=True, sello_sobre=None):
    im = Image.new("RGB", (N, N), fondo)
    if papel:
        im = textura(im, 0.035)
    d = ImageDraw.Draw(im)
    # sello: círculo bermellón abajo a la derecha, como el sol del grabado
    r = 104; cx, cy = 778, 786
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=sello)
    f = ImageFont.truetype(FUENTE, 640, index=2)  # W6
    caja = d.textbbox((0, 0), "か", font=f)
    w, h = caja[2] - caja[0], caja[3] - caja[1]
    d.text(((N - w) / 2 - caja[0] - 62, (N - h) / 2 - caja[1] - 66), "か", font=f, fill=tinta)
    return im
out = sys.argv[1]
icono("#F6F0E4", "#221C18", "#C8402B").save(f"{out}/icono.png")
icono("#1C1814", "#F3EADB", "#E5674F").save(f"{out}/icono-oscuro.png")
# Tintado: escala de grises sobre negro; iOS aplica el color elegido por el usuario.
icono("#000000", "#FFFFFF", "#9A9A9A", papel=False).convert("L").convert("RGB").save(f"{out}/icono-tintado.png")
