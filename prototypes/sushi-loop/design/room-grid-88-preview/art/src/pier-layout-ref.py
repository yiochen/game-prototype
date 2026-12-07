# Layout reference for the #88 pier backdrop: 5x4 plots (magenta), streets between all of them.
import sys
from PIL import Image, ImageDraw
W,H=900,1950; im=Image.new('RGB',(W,H),(40,110,170)); d=ImageDraw.Draw(im)
d.rectangle([0,0,W,230],fill=(230,220,200))
x0,y0=40,280; u=140; g=30
d.rectangle([x0-10,y0-10,x0+5*u+6*g+10,y0+4*u+5*g+10],fill=(190,140,90))
for r in range(4):
  for c in range(5):
    x=x0+g+c*(u+g); y=y0+g+r*(u+g)
    d.rectangle([x,y,x+u,y+u],fill=(255,0,255))
im.save(sys.argv[1])
