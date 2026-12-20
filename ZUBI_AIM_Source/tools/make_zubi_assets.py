import json
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1]
branding = root / 'branding'
branding.mkdir(exist_ok=True)
app_assets = root / 'AppNew/ThreeOneOSFive/Assets.xcassets'
bg = '#0C0E10'
volt = '#D1F538'
white = '#EFF3E8'
scale = 3
size = 1024
im = Image.new('RGB', (size * scale, size * scale), bg)
d = ImageDraw.Draw(im)
def poly(pts, fill):
    d.polygon([(int(x*scale),int(y*scale)) for x,y in pts], fill=fill)
def line(pts, fill, width):
    d.line([(int(x*scale),int(y*scale)) for x,y in pts], fill=fill, width=width*scale, joint='curve')
# Outer chamfered plate, a Z silhouette, corner sights and a small index slash.
plate = [(164,108),(860,108),(916,164),(916,860),(860,916),(164,916),(108,860),(108,164)]
poly(plate, volt)
poly([(190,145),(834,145),(879,190),(879,834),(834,879),(190,879),(145,834),(145,190)],bg)
z = [(274,278),(758,278),(758,386),(477,634),(758,634),(758,758),(262,758),(262,650),(544,402),(274,402)]
poly(z, volt)
line([(194,334),(194,194),(334,194)],white,8)
line([(830,690),(830,830),(690,830)],white,8)
poly([(672,194),(716,194),(748,226),(704,226)],volt)
im = im.resize((1024,1024), Image.Resampling.LANCZOS)
im.save(app_assets / 'AppIcon.appiconset/AppIcon-1024.png')
im.save(branding / 'ZUBI_AIM_Icon.png')
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<rect width="1024" height="1024" fill="{bg}"/>
<path fill="{volt}" fill-rule="evenodd" d="M164 108H860L916 164V860L860 916H164L108 860V164Z M190 145H834L879 190V834L834 879H190L145 834V190Z"/>
<path fill="{volt}" d="M274 278H758V386L477 634H758V758H262V650L544 402H274Z"/>
<path fill="none" stroke="{white}" stroke-width="8" d="M194 334V194H334 M830 690V830H690"/>
<path fill="{volt}" d="M672 194H716L748 226H704Z"/>
</svg>'''
(branding / 'ZUBI_AIM_Icon.svg').write_text(svg)
menu = app_assets / 'ZubiLogo.imageset'
menu.mkdir(exist_ok=True)
im.resize((256,256),Image.Resampling.LANCZOS).save(menu/'ZubiLogo.png')
(menu / 'Contents.json').write_text(json.dumps({'images':[{'filename':'ZubiLogo.png','idiom':'universal'}],'info':{'author':'xcode','version':1}},indent=2))
# Replace the legacy bundled wallpaper as well, even though views use native Canvas.
back = Image.new('RGB',(1170,2532),bg)
bd = ImageDraw.Draw(back)
for x in range(0,1170,108): bd.line((x,0,x,2532),fill='#14181A',width=1)
for y in range(0,2532,108): bd.line((0,y,1170,y),fill='#14181A',width=1)
bd.line((760,0,1170,410),fill='#29331B',width=3)
back.save(app_assets / 'Background.imageset/background.png')
print('Created original SVG + opaque RGB 1024px app icon + menu logo + background')
