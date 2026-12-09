#!/usr/bin/env python3
"""Rigenera le immagini di prova (serve Pillow). Sono piccole e già nel repository: lo script resta
per sapere come sono fatte. Ogni immagine ha un quadrato rosso in alto a sinistra e uno blu in basso
a destra, su fondo verde: così i test vedono se è stata girata."""
import os
from PIL import Image, ImageDraw
qui = os.path.dirname(os.path.abspath(__file__))
def foto(larga, alta):
    immagine = Image.new('RGB', (larga, alta), (40, 160, 70))
    disegno = ImageDraw.Draw(immagine)
    disegno.rectangle([0, 0, larga // 4, alta // 4], fill=(230, 20, 20))
    disegno.rectangle([larga - larga // 4, alta - alta // 4, larga, alta], fill=(20, 20, 230))
    return immagine
def salva(nome, immagine, **opzioni):
    immagine.save(os.path.join(qui, nome), **opzioni)
salva('dritta.jpg', foto(480, 320), quality=85)
exif = Image.Exif(); exif[0x0112] = 6          # da girare di 90° in senso orario
exif[0x010F] = 'Fotocamera di prova'           # un dato che non deve passare
salva('girata.jpg', foto(480, 320), quality=85, exif=exif)
salva('progressiva.jpg', foto(480, 320), quality=85, progressive=True)
salva('grigia.jpg', foto(480, 320).convert('L'), quality=85)
salva('perdita.webp', foto(400, 300), quality=80)
salva('senza-perdita.webp', foto(400, 300), lossless=True)
trasparente = foto(400, 300).convert('RGBA')
ImageDraw.Draw(trasparente).rectangle([0, 150, 199, 300], fill=(0, 0, 0, 0))   # in basso a sinistra: vuoto
salva('trasparente.png', trasparente)
salva('trasparente.webp', trasparente, quality=80)
salva('tavolozza.gif', foto(200, 150))
animata = [foto(64, 48), foto(64, 48).rotate(180)]
animata[0].save(os.path.join(qui, 'animata.webp'), save_all=True, append_images=animata[1:], duration=200)
# la foto di un telefono recente: 49,9 milioni di punti, da decodificare già ridotta
salva('grande.jpg', foto(8160, 6120), quality=60)
# progressiva e sopra gli 8 milioni di punti: rifiutata (il decodificatore la terrebbe tutta in memoria)
salva('progressiva-grande.jpg', foto(3000, 2700), quality=60, progressive=True)
# quadricromia, come la scrive un programma di grafica
salva('cmyk.jpg', foto(480, 320).convert('CMYK'), quality=85)
