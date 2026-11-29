import sys
from PIL import Image, ImageDraw, ImageFont
W,H=900,1950; im=Image.new('RGB',(W,H),(40,110,170)); d=ImageDraw.Draw(im)
d.rectangle([0,0,W,230],fill=(230,220,200))
x0,y0=40,280; u=140; g=30
d.rectangle([x0-10,y0-10,x0+5*u+6*g+10,y0+4*u+5*g+10],fill=(190,140,90))
col={'L':(110,110,110),'K':(220,80,60),'G':(60,170,90),'D':(240,200,40),'E':(240,230,210),'T':(140,100,70)}
lay=["LLLLL","LLTLL","LGKEL","LKGDL"]
try: f=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',40)
except: f=None
for r,row in enumerate(lay):
  for c,k in enumerate(row):
    x=x0+g+c*(u+g); y=y0+g+r*(u+g)
    d.rectangle([x,y,x+u,y+u],fill=col[k]); d.text((x+u/2,y+u/2),k,fill='black',font=f,anchor='mm')
im.save(sys.argv[1])
