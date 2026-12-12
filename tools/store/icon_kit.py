import numpy as np, math
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops, ImageFont
R='/home/claude/splat-and-tame/assets/ui/'
S=1024  # work at 2x, save 512
def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
def radial(c_in,c_mid,c_out,cy=0.42):
    y,x=np.mgrid[0:S,0:S]; d=np.sqrt((x-S/2)**2+(y-S*cy)**2)/(S*0.72); d=np.clip(d,0,1)
    a=np.array(c_in,float);b=np.array(c_mid,float);c=np.array(c_out,float)
    t1=np.clip(d/0.55,0,1)[...,None]; t2=np.clip((d-0.55)/0.45,0,1)[...,None]
    col=np.where(d[...,None]<0.55,a+(b-a)*t1,b+(c-b)*t2)
    return Image.fromarray(col.astype(np.uint8),'RGB').convert('RGBA')
def rays(img,colour=(255,255,255),op=0.22,n=16,cy=0.42,rot=0):
    m=Image.new('L',(S,S),0); d=ImageDraw.Draw(m); cx,cyy=S/2,S*cy; r=S*1.2
    for i in range(n):
        a0=math.radians(rot+i*360/n); a1=a0+math.radians(360/n*0.45)
        d.polygon([(cx,cyy),(cx+r*math.cos(a0),cyy+r*math.sin(a0)),(cx+r*math.cos(a1),cyy+r*math.sin(a1))],fill=255)
    y,x=np.mgrid[0:S,0:S]; fall=np.clip(1-np.sqrt((x-cx)**2+(y-cyy)**2)/(S*0.75),0,1)
    a=(np.asarray(m,float)/255*fall*op*255).astype(np.uint8)
    lay=Image.new('RGBA',(S,S),colour+(0,)); lay.putalpha(Image.fromarray(a)); img.alpha_composite(lay)
def glow(img,colour,r,op,cy=0.42):
    y,x=np.mgrid[0:S,0:S]; d=np.sqrt((x-S/2)**2+(y-S*cy)**2)/r
    a=(np.clip(1-d,0,1)**1.6*op*255).astype(np.uint8)
    lay=Image.new('RGBA',(S,S),colour+(0,)); lay.putalpha(Image.fromarray(a)); img.alpha_composite(lay)
def vignette(img,op=0.35):
    y,x=np.mgrid[0:S,0:S]; d=np.sqrt((x-S/2)**2+(y-S/2)**2)/(S*0.72)
    a=(np.clip((d-0.55)/0.45,0,1)**1.5*op*255).astype(np.uint8)
    lay=Image.new('RGBA',(S,S),(10,0,30,0)); lay.putalpha(Image.fromarray(a)); img.alpha_composite(lay)
SP=Image.open(R+'sparkle_4pt.png').convert('RGBA')
def sparkles(img,pts):
    for (x,y,s) in pts:
        sp=SP.resize((int(s),int(s)),Image.LANCZOS)
        img.alpha_composite(sp,(int(x-s/2),int(y-s/2)))
def stroke(obj,w,colour):
    a=obj.split()[3]
    big=a.filter(ImageFilter.MaxFilter(w*2+1)) if w*2+1<=25 else a
    for _ in range(max(0,(w*2+1-25)//24+ (1 if w*2+1>25 else 0))):
        big=big.filter(ImageFilter.MaxFilter(25))
    lay=Image.new('RGBA',obj.size,colour+(0,)); lay.putalpha(big)
    lay.alpha_composite(obj); return lay
def place(img,obj,frac,cy=0.47,shadow=True,rim=(255,255,255),rimw=10):
    obj=obj.copy(); bb=obj.getbbox(); obj=obj.crop(bb)
    sc=frac*S/max(obj.size); obj=obj.resize((int(obj.width*sc),int(obj.height*sc)),Image.LANCZOS)
    pad=40; o=Image.new('RGBA',(obj.width+2*pad,obj.height+2*pad),(0,0,0,0)); o.alpha_composite(obj,(pad,pad))
    if rim: o=stroke(o,rimw,rim)
    x=(S-o.width)//2; y=int(S*cy-o.height/2)
    if shadow:
        sh=Image.new('RGBA',o.size,(20,0,40,0)); sh.putalpha(o.split()[3].point(lambda v:int(v*0.45)).filter(ImageFilter.GaussianBlur(18)))
        img.alpha_composite(sh,(x+6,y+22))
    img.alpha_composite(o,(x,y))
def pop(obj,col=1.3,con=1.08,bri=1.04):
    a=obj.split()[3]; rgb=obj.convert('RGB')
    rgb=ImageEnhance.Color(rgb).enhance(col); rgb=ImageEnhance.Contrast(rgb).enhance(con); rgb=ImageEnhance.Brightness(rgb).enhance(bri)
    o=rgb.convert('RGBA'); o.putalpha(a); return o
def gradfill(mask,top,bot):
    h=mask.size[1]; g=np.zeros((h,mask.size[0],3))
    t=np.linspace(0,1,h)[:,None,None]; g[:]=np.array(top)+(np.array(bot)-np.array(top))*t
    im=Image.fromarray(g.astype(np.uint8)).convert('RGBA'); im.putalpha(mask); return im
def shape(drawfn,size=S):
    m=Image.new('L',(size,size),0); drawfn(ImageDraw.Draw(m)); return m
def blob(img,drawfn,top,bot,out=(40,20,60),ow=22,hl=None):
    m=shape(drawfn)
    o=Image.new('RGBA',(S,S),out+(0,)); o.putalpha(m.filter(ImageFilter.MaxFilter(ow|1)) if ow<=25 else m.filter(ImageFilter.MaxFilter(25)).filter(ImageFilter.MaxFilter(ow-24|1)))
    img.alpha_composite(o)
    inner=m.filter(ImageFilter.MinFilter(9))
    img.alpha_composite(gradfill(inner,top,bot))
    # bottom shade band
    if hl: 
        h=shape(hl); hh=Image.new('RGBA',(S,S),(255,255,255,0)); hh.putalpha(h.point(lambda v:int(v*0.75)).filter(ImageFilter.GaussianBlur(3))); img.alpha_composite(hh)
def paw():
    img=Image.new('RGBA',(S,S),(0,0,0,0))
    P1,P2=(255,214,232),(240,110,170)
    blob(img,lambda d:d.rounded_rectangle((300,470,720,820),150,fill=255),P1,P2,hl=lambda d:d.rounded_rectangle((370,520,520,590),35,fill=255))
    for (x,y,a) in [(225,330,0),(400,215,0),(620,215,0),(795,330,0)]:
        blob(img,lambda d,x=x,y=y:d.ellipse((x-95,y-115,x+95,y+115),fill=255),P1,P2,hl=lambda d,x=x,y=y:d.ellipse((x-55,y-85,x-5,y-30),fill=255))
    # +2 badge
    blob(img,lambda d:d.rounded_rectangle((610,640,960,960),95,fill=255),(150,250,120),(40,170,70),hl=lambda d:d.rounded_rectangle((660,670,860,720),25,fill=255))
    f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',210)
    t=Image.new('RGBA',(S,S),(0,0,0,0)); ImageDraw.Draw(t).text((785,805),"+2",font=f,anchor="mm",fill=(255,255,255),stroke_width=16,stroke_fill=(30,60,30))
    img.alpha_composite(t); return img
def paw2():
    img=Image.new('RGBA',(S,S),(0,0,0,0))
    P1,P2=(255,205,228),(222,70,145)
    def pad(d):
        d.ellipse((300,520,560,800),fill=255); d.ellipse((460,520,720,800),fill=255); d.ellipse((360,450,660,700),fill=255)
    blob(img,pad,P1,P2,hl=lambda d:d.rounded_rectangle((390,500,560,560),30,fill=255))
    for (x,y) in [(215,360),(395,235),(625,235),(805,360)]:
        blob(img,lambda d,x=x,y=y:d.ellipse((x-92,y-112,x+92,y+112),fill=255),P1,P2,hl=lambda d,x=x,y=y:d.ellipse((x-55,y-85,x-5,y-30),fill=255))
    blob(img,lambda d:d.rounded_rectangle((620,650,965,965),95,fill=255),(150,250,120),(30,160,60),hl=lambda d:d.rounded_rectangle((670,680,870,728),24,fill=255))
    f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',210)
    t=Image.new('RGBA',(S,S),(0,0,0,0)); ImageDraw.Draw(t).text((793,812),"+2",font=f,anchor="mm",fill=(255,255,255),stroke_width=16,stroke_fill=(25,70,30))
    img.alpha_composite(t); return img
def key(path):
    a=np.asarray(Image.open(path).convert('RGB')).astype(float)
    M=np.array([255,0,255.])
    d=np.sqrt(((a-M)**2).sum(2))
    al=np.clip((d-30)/90,0,1)
    fg=a.copy()
    # despill magenta: pull R and B down towards G where partially keyed
    spill=(1-al)[...,None]
    fg[...,0]=np.minimum(fg[...,0], fg[...,1]+ (fg[...,0]-fg[...,1])*al + 40*al)
    fg[...,2]=np.minimum(fg[...,2], fg[...,1]+ (fg[...,2]-fg[...,1])*al + 40*al)
    out=np.dstack([np.clip(fg,0,255),al*255]).astype(np.uint8)
    im=Image.fromarray(out,'RGBA')
    # remove isolated speckle: erode alpha slightly
    return im
