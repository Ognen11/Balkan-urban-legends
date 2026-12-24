"""Makes the book's pages: aged paper, the writing, and the pen drawings on top.
blender -b --python pages.py -- <out folder> <first picture of the last page, ..._c.png>"""
import sys,os,tempfile,blf,imbuf,numpy as np,OpenImageIO as oi
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import ink
from ink import blur,sm,onpaper,save
F=os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../../..')+'/Models/BabaRoga/Props/BlenderSource/scripts/art/'
W,H=1080,1400
def big(rng,h,w,cell,s):
    n=blur(rng.normal(size=(h//cell+3,w//cell+3)).astype('f'),s);n/=n.std();k=np.kron(n,np.ones((cell,cell),'f'))[:h,:w];return blur(k,cell*.6)
def paper(seed,w=W,h=H,gutter=None):
    r=np.random.default_rng(seed);y,x=np.mgrid[0:h,0:w].astype('f')
    v=.028*big(r,h,w,24,3)+.018*big(r,h,w,6,1.5)+.014*blur(r.normal(size=(h,w)).astype('f'),.8)*2
    v+=.018*np.sin(y/ h*2*np.pi*46+big(r,h,w,24,3)*.4)*.35                  # laid lines of handmade paper
    e=np.minimum(np.minimum(x,w-1-x),np.minimum(y,h-1-y))/W+.006*big(r,h,w,4,1.5)+.006*big(r,h,w,24,3);v-=.22*sm(.060,-.01,e)+.10*sm(.22,.0,e)
    for _ in range(4):                                                        # damp stains with a darker rim
        cx,cy,R=r.uniform(0,w),r.uniform(0,h),r.uniform(.06,.2)*W;d=np.hypot(x-cx,y-cy)/R+.10*big(r,h,w,12,2);v-=.035*sm(1.05,.9,d)+.05*np.exp(-((d-1)/.035)**2)
    for _ in range(70):
        cx,cy,R=r.uniform(0,w),r.uniform(0,h),r.exponential(2.2)+.8;a,b=int(cy),int(cx);q=int(R*3)+2;Y0,X0=max(0,a-q),max(0,b-q);s=np.s_[Y0:a+q,X0:b+q];v[s]-=.13*np.exp(-((x[s]-cx)**2+(y[s]-cy)**2)/R**2)
    v=np.clip(1+v,.2,1.1)[...,None];return np.clip(ink.PAPER*np.concatenate([v**.8,v**1.05,v**1.5],2),0,1)
def text(lines,seed,w=W,h=H):
    "lines: (text, font, size, y, centre x, colour channel). Written in ink that pools and thins."
    out=[np.ones((h,w),'f'),np.ones((h,w),'f')];r=np.random.default_rng(seed)
    for t,f,s,y,x,c in lines:
        i=blf.load(F+f);blf.size(i,s);blf.color(i,1,1,1,1);im=imbuf.new((w,h));tmp=os.path.join(tempfile.gettempdir(),'book_text.png')
        with blf.bind_imbuf(i,im):blf.position(i,x-blf.dimensions(i,t)[0]/2,h-y,0);blf.draw_buffer(i,t)
        imbuf.write(im,filepath=tmp);a=oi.ImageBuf(tmp).get_pixels(oi.FLOAT)[...,-1 if 0 else 0];out[c]=np.minimum(out[c],1-a)
    boil=np.random.default_rng(seed+50);p=1-.16*np.clip(big(r,h,w,8,2)+.4,0,2)
    return [np.clip(ink.warp(1-blur(1-o,.5)*p,boil,.9),0,1) for o in out]
def rule(b,seed,m=66,w=W,h=H):
    "A border ruled by hand: two lines that do not quite meet."
    r=np.random.default_rng(seed);y,x=np.mgrid[0:h,0:w].astype('f');n1,n2=big(r,h,w,40,3)*1.1,big(r,h,w,40,3)*1.1
    for o,wd in((0,1.5),(13,.8)):
        k=m+o
        for d,lo,hi,t in((np.abs(x+n1-k),k-9,h-k+7,y),(np.abs(x+n1-(w-k)),k-6,h-k+10,y),(np.abs(y+n2-k),k-8,w-k+9,x),(np.abs(y+n2-(h-k)),k-10,w-k+6,x)):
            b=np.minimum(b,1-np.clip(wd-d+.5,0,1)*.85*((t>lo)&(t<hi)))
    return b
U,M_,K='UnifrakturMaguntia-Book.ttf','marck.ttf','kurale.ttf'
WORDS={'baba':('Баба Рога',['Живи на мрачним','и скривеним местима','и излази ноћу','како би отела децу','која не слушају родитеље.']),    # shortened from Ogi's own texts
 'drekavac':('Дрекавац',['Душа некрштеног детета','која не може да нађе мир.','','Његово појављивање и дрека','најављују несрећу,','болест или смрт у селу.']),
 'karakondzula':('Караконџула',['Вреба људе ноћу.','','Када ухвати жртву,','скаче јој на леђа','и тера је да је носи','све до првих петлова.']),
 'lady':('Српска плешућа дама',['Појављује се','на пустим улицама','касно ноћу.','','Ако је пролазници','прекину у плесу,','почиње да их јури.'])}
def words(k,seed):
    t,L=WORDS[k];T=[(t[0],K,250,400,W/2,1),(t,K,104 if len(t)<10 else 92 if len(t)<15 else 76,560,W/2,1)];y=700
    for l in L:
        if l:T.append((l,M_,58,y,W/2,0))
        y+=78 if l else 44
    b,r=text(T,seed);return rule(b,seed),r
def title():
    b,r=text([('Легенде',K,150,560,W/2,1),('Балкана',K,150,730,W/2,1),('записано онако',M_,60,960,W/2,0),('како се приповеда',M_,60,1035,W/2,0)],77);return rule(b,77),r
def cover():
    "Gold tooling pressed into the leather, rubbed away where hands have held it."
    b,r=text([('ЛЕГЕНДЕ',K,150,600,W/2,0),('БАЛКАНА',K,150,780,W/2,0)],99);g=np.random.default_rng(99)
    for m in(80,104,190):b=rule(b,99+m,m)
    y,x=np.mgrid[0:H,0:W].astype('f')
    d1,d2=np.hypot(x-W/2,y-370),np.hypot(x-W/2-34,y-352)                      # a thin moon over the title
    b=np.minimum(b,1-np.clip(74.5-d1,0,1)*np.clip(d2-69.5,0,1))
    for dx in(-60,0,60):b=np.minimum(b,1-np.clip(9.5-np.abs(x-W/2-dx)-np.abs(y-930),0,1))
    n=big(g,H,W,10,2);return (1-b)*np.clip(.62+.34*n,.06,1)
def spread(b,r):
    "The last drawing runs across both pages."
    return onpaper(b,r,paper(60,2*W,H))
def fit(a):
    "Centre a 16:9 drawing on the double page, filling its width."
    h=round(2*W*9/16);yi=np.linspace(0,a.shape[0]-1.01,h);xi=np.linspace(0,a.shape[1]-1.01,2*W);i,j=yi.astype(int),xi.astype(int);fy,fx=(yi-i)[:,None],(xi-j)[None]
    s=(a[i][:,j]*(1-fx)+a[i][:,j+1]*fx)*(1-fy)+(a[i+1][:,j]*(1-fx)+a[i+1][:,j+1]*fx)*fy;o=np.ones((H,2*W),'f');t=(H-h)//2;o[t:t+h]=s;return o
if __name__=='__main__':
    O=sys.argv[sys.argv.index('--')+1:][0]+'/'
    for i,k in enumerate(WORDS):
        b,r=words(k,20+i);save(onpaper(b,r,paper(20+i)),O+'text_'+k+'.png');save(paper(40+i),O+'paper_'+k+'.png');print('PAGE',k)
    b,r=title();save(onpaper(b,r,paper(77)),O+'title.png');save(cover(),O+'cover.png');b,r,_=ink.draw(sys.argv[-1],3);s=spread(fit(b),fit(r));save(s[:,:W],O+'last_left.png');save(s[:,W:],O+'last_right.png');save(paper(90),O+'endpaper.png')
