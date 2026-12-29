# Original procedural textures for the mountain (signs, research notes, carved-symbol sketches). Max 1024 px.
import numpy as np, cv2, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/textures/generated/'
WOOD='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_diff_1k.jpg'
PAPER='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_a.png'
FB='/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf'; FI='/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf'
rng=np.random.default_rng(7)
def grunge(w,h,scale,seed):
    r=np.random.default_rng(seed); n=np.zeros((h,w),np.float32)
    for o in range(5):
        s=max(2,int(scale/(2**o))); small=r.random((h//s+2,w//s+2)).astype(np.float32)
        n+=cv2.resize(small,(w,h),interpolation=cv2.INTER_CUBIC)[:h,:w]/(2**o)
    return (n-n.min())/(n.max()-n.min())
def sign(text_lines,name,w=1024,h=384,seed=1):
    wood=cv2.imread(WOOD); wood=cv2.resize(wood[0:400,0:1024],(w,h)); wood=cv2.cvtColor(wood,cv2.COLOR_BGR2RGB)
    img=Image.fromarray(wood); d=ImageDraw.Draw(img)
    y=40
    for k,(t,sz) in enumerate(text_lines):
        f=ImageFont.truetype(FB,sz); tw=d.textlength(t,font=f)
        layer=Image.new('L',(w,h),0); dl=ImageDraw.Draw(layer)
        dl.text(((w-tw)/2+random.uniform(-10,10),y),t,font=f,fill=255)
        layer=layer.rotate(random.uniform(-2.5,2.5),resample=Image.BICUBIC,center=(w/2,y+sz/2))
        m=np.array(layer).astype(np.float32)/255
        m=cv2.GaussianBlur(m,(0,0),1.2)
        g=grunge(w,h,40,seed+k); m*=np.clip((g-0.25)*2.5,0,1)            # flaked paint
        drip=np.zeros_like(m)
        for x in np.where(m.max(0)>0.5)[0][::23]:
            ys=np.where(m[:,x]>0.5)[0]
            if len(ys) and random.random()<0.4: cv2.line(drip,(int(x),int(ys.max())),(int(x),int(ys.max()+random.randint(8,40))),1.0,2)
        m=np.maximum(m,cv2.GaussianBlur(drip,(0,0),1)*0.8)
        a=np.array(img).astype(np.float32); paint=np.array([92,18,14],np.float32) if k==0 else np.array([40,30,26],np.float32)
        a=a*(1-m[...,None]*0.92)+paint*m[...,None]*0.92; img=Image.fromarray(a.clip(0,255).astype(np.uint8)); d=ImageDraw.Draw(img)
        y+=sz+30
    a=np.array(img).astype(np.float32); g=grunge(w,h,90,seed+9); a*=(0.75+0.35*g[...,None]); 
    Image.fromarray(a.clip(0,255).astype(np.uint8)).save(OUT+name)
random.seed(3)
sign([('НЕ ИДИ ДАЉЕ',92),('ПЛАНИНА ЈЕ ЊЕГОВА',50)],'sign_board_a.png',seed=1)
sign([('НАЗАД!',120),('ЗАБРАЊЕНО',58)],'sign_board_b.png',seed=5)
# ---- research notes (paper + handwriting + symbol sketches) ----
g1=grunge(768,1024,120,31); g2=grunge(768,1024,25,32)
base=np.array([196,178,140],np.float32)[None,None,:]*(0.82+0.18*g1[...,None])*(0.94+0.08*g2[...,None])
yy,xx=np.mgrid[0:1024,0:768]; edge=np.minimum(np.minimum(xx,767-xx),np.minimum(yy,1023-yy)).astype(np.float32)
base*=(0.7+0.3*np.clip(edge/90,0,1))[...,None]
for k in range(3):
    cx,cy,rr=rng.integers(100,668),rng.integers(100,924),rng.integers(40,120)
    m=((xx-cx)**2+(yy-cy)**2<rr*rr).astype(np.float32); m=cv2.GaussianBlur(m,(0,0),12)
    base*=(1-0.12*m)[...,None]
paper=Image.fromarray(base.clip(0,255).astype(np.uint8))
def note(name,lines,sketch,seed):
    img=paper.copy(); d=ImageDraw.Draw(img); r=random.Random(seed)
    f=ImageFont.truetype(FI,30); y=70
    for t in lines:
        x=60+r.uniform(-6,6)
        for ch in t:
            d.text((x,y+r.uniform(-1.5,1.5)),ch,font=f,fill=(48+r.randint(0,15),36,30))
            x+=d.textlength(ch,font=f)*r.uniform(0.95,1.05)
        y+=46
    sketch(d,y,r)
    a=np.array(img).astype(np.float32); g=grunge(768,1024,60,seed); a*=(0.85+0.2*g[...,None])
    Image.fromarray(a.clip(0,255).astype(np.uint8)).save(OUT+name)
INK=(40,30,26)
def sk_symbols(d,y,r):
    cx=[160,384,608]; cy=y+150
    # eye
    d.arc((cx[0]-90,cy-50,cx[0]+90,cy+50),200,340,fill=INK,width=4); d.arc((cx[0]-90,cy-50,cx[0]+90,cy+50),20,160,fill=INK,width=4); d.ellipse((cx[0]-22,cy-22,cx[0]+22,cy+22),outline=INK,width=4)
    # hand
    d.rectangle((cx[1]-35,cy-10,cx[1]+35,cy+55),outline=INK,width=4)
    for k in range(4): d.line((cx[1]-27+k*18,cy-10,cx[1]-27+k*18,cy-60+abs(k-1.5)*8),fill=INK,width=5)
    d.line((cx[1]+35,cy+20,cx[1]+65,cy-5),fill=INK,width=5)
    # heart
    d.ellipse((cx[2]-50,cy-40,cx[2],cy+5),outline=INK,width=4); d.ellipse((cx[2],cy-40,cx[2]+50,cy+5),outline=INK,width=4)
    d.line((cx[2]-49,cy-5,cx[2],cy+60),fill=INK,width=4); d.line((cx[2]+49,cy-5,cx[2],cy+60),fill=INK,width=4)
    f=ImageFont.truetype(FI,26)
    for c,t in zip(cx,['ОКО','РУКА','СРЦЕ']): d.text((c-30,cy+80),t,font=f,fill=INK)
    # triangle linking them
    d.line((cx[0],cy+130,cx[2],cy+130),fill=INK,width=2); d.line((cx[0],cy+130,cx[1],cy+250),fill=INK,width=2); d.line((cx[2],cy+130,cx[1],cy+250),fill=INK,width=2)
    d.ellipse((cx[1]-30,cy+150,cx[1]+30,cy+210),outline=(110,20,16),width=5)
def sk_altar(d,y,r):
    x0,y0=150,y+60
    d.rectangle((x0,y0+80,x0+460,y0+200),outline=INK,width=4); d.rectangle((x0-30,y0+60,x0+490,y0+85),outline=INK,width=4)
    d.ellipse((x0+180,y0+62,x0+280,y0+82),outline=(110,20,16),width=4)
    d.rectangle((x0+205,y0-60,x0+255,y0+60),outline=INK,width=4); d.line((x0+230,y0-50,x0+230,y0+40),fill=INK,width=4); d.line((x0+205,y0-25,x0+255,y0-25),fill=INK,width=4)
    f=ImageFont.truetype(FI,24); d.text((x0+290,y0-30),'← крст овде',font=f,fill=INK); d.text((x0+300,y0+40),'← крв',font=f,fill=(110,20,16))
def sk_creature(d,y,r):
    # crude silhouette: hunched biped with long neck and beak-like head
    pts=[(300,y+380),(330,y+250),(300,y+170),(340,y+100),(400,y+60),(470,y+70),(420,y+95),(395,y+130),(420,y+200),(450,y+260),(430,y+380)]
    d.line(pts,fill=INK,width=5,joint='curve')
    d.line((330,y+250,250,y+300),fill=INK,width=4); d.line((420,y+200,520,y+250),fill=INK,width=4)
    for k in range(6): d.line((250+k*6,y+300,240+k*9,y+325),fill=INK,width=2)
    f=ImageFont.truetype(FI,24); d.text((470,y+300),'вришти као дете',font=f,fill=INK)
note('note_symbols.png',['Три стуба на врху планине.','Око види. Рука даје. Срце живи.','Редослед мора бити исти','као у дворцу алхемичара.'],sk_symbols,11)
note('note_altar.png',['Олтар памти старе обреде.','Крв мртвог дрекавца у чашу,','крст у камено лежиште.','Тек тада круг може да га веже.'],sk_altar,12)
note('note_creature.png',['Чуо сам га поново ноћас.','Не излази на светло зоре.','Пратио ме до кланца.','Не смем више да силазим.'],sk_creature,13)
# breakup noise for shaders
g=(grunge(512,512,64,21)*255).astype(np.uint8); cv2.imwrite(OUT+'mr_breakup_noise.png',g)
print('textures ok')
