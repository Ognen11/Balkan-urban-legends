"""Stage 1: fit the old Lady head to the Bloodstained head plates (01 front, 02 left profile).
blender -b ..\\SerbianDancingLady_Dance.blend --python head_fit.py -- ROOT
Only the nose and upper lip are too long/forward on the old head (brow, eyes, lips and chin already
line up with the profile plate once its rows are remapped onto the front plate). Saves ROOT\\data\\stage1_head.blend."""
import bpy, sys, os, numpy as np
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
REF=os.path.join(os.path.dirname(ROOT),'ModelingReferences','Bloodstained')
SPX=0.000277; CY=0.001; CZ=1.5631          # head plate framing (eye spacing 267 px = 74 mm)
def row_to_z(r): return CZ-(r-627)*SPX
def px_to_y(p): return CY+(p-627)*SPX
im=bpy.data.images.load(os.path.join(REF,'02_DancingLady_Head_Left_Profile.png')); w,h=im.size
a=np.array(im.pixels[:],np.float32).reshape(h,w,4)[::-1,:,:3]
bg=np.median(a[:,:60].reshape(-1,3),0); d=np.abs(a-bg).sum(2)
ref=np.array([np.argmax(d[y]>0.15) for y in range(h)]).astype(float)
face=bpy.data.objects['Face and neck']
co=np.array([v.co[:] for v in face.data.vertices])
mid=np.abs(co[:,0])<0.004
pz=627-(co[:,2]-CZ)/SPX; py=(co[:,1]-CY)/SPX+627
model=np.full(h,np.nan)
for r in range(400,1100):
    s=mid&(np.abs(pz-r)<=2)&(py<700)
    if s.any(): model[r]=py[s].min()
# profile-plate rows -> front-plate/model rows (nose tip, subnasale, stomion, chin, menton)
A=np.array([545,685,745,800,932,978]); B=np.array([545,737,790,852,935,985])
mrows=np.arange(545,990); refm=np.interp(np.interp(mrows,B,A),np.arange(h),ref)
mm=model[mrows]; ok=np.isfinite(mm)
chin=(mrows>=890)&(mrows<=975)&ok
off=np.nanmean(mm[chin]-refm[chin]); refm=refm+off
# cheek plane per row: front-most y of the face at |x| 25-35 mm
band=(np.abs(co[:,0])>0.025)&(np.abs(co[:,0])<0.035)&(co[:,1]<0.0)
ycheek=np.full(h,np.nan)
for r in range(400,1100):
    s_=band&(np.abs(pz-r)<=3)
    if s_.any(): ycheek[r]=py[s_].min()
yc=ycheek[mrows]; okc=np.isfinite(yc)
yc=np.interp(mrows,mrows[okc],yc[okc])
k=np.exp(-0.5*(np.arange(-20,21)/7.0)**2); k/=k.sum()
yc=np.convolve(np.pad(yc,20,mode='edge'),k,'valid')
mmi=np.interp(mrows,mrows[ok],mm[ok])
prot_m=yc-mmi; prot_r=yc-np.minimum(refm,yc)
sc=np.where(prot_m>8,np.clip(prot_r/np.maximum(prot_m,1e-6),0.25,1.0),1.0)
k=np.exp(-0.5*(np.arange(-12,13)/4.0)**2); k/=k.sum()
sc=np.convolve(np.pad(sc,12,mode='edge'),k,'valid')
win=np.clip((mrows-565)/15,0,1)*np.clip((805-mrows)/12,0,1)
sc=1-(1-sc)*win
zr=row_to_z(mrows); o_=np.argsort(zr); zs=zr[o_]; scs=sc[o_]; ycs=np.array([px_to_y(v) for v in yc])[o_]
print('protrusion scale min',sc.min(),'at row',mrows[np.argmin(sc)])
def field(P):
    x,y,z=P[:,0],P[:,1],P[:,2]
    s_=np.interp(z,zs,scs,left=1,right=1); yp=np.interp(z,zs,ycs)
    wx=np.exp(-(x/0.024)**4)
    front=np.clip((yp-y)/0.004,0,1)           # only what stands in front of the cheek plane
    out=np.zeros_like(P)
    out[:,1]=(yp+(y-yp)*s_-y)*wx*front
    return out
for o in bpy.data.objects:
    if o.type!='MESH': continue
    me=o.data; n=len(me.vertices)
    P=np.empty(n*3,np.float32); me.vertices.foreach_get('co',P); P=P.reshape(-1,3)
    if P[:,2].max()<1.3: continue
    Dv=field(P.astype(np.float64))
    if np.abs(Dv).max()<1e-6: continue
    me.vertices.foreach_set('co',(P+Dv).astype(np.float32).ravel()); me.update()
    print('moved',o.name,'max mm',np.abs(Dv).max()*1000)
# close the mouth slit (the plates show closed lips); the Jaw bone can still open it
me=face.data; co=np.array([v.co[:] for v in me.vertices])
mi=[i for i,m in enumerate(me.materials) if m and m.name=='Mouth interior'][0]
mv=sorted({v for p_ in me.polygons if p_.material_index==mi for v in p_.vertices})
mc=co[mv]; zc=0.5*(mc[:,2].min()+mc[:,2].max())
xb=np.linspace(-0.04,0.04,41); gx=np.zeros(len(xb))
for i,xx in enumerate(xb):
    s_=np.abs(mc[:,0]-xx)<0.003
    if s_.any(): gx[i]=max(0.0,0.5*(mc[s_,2].max()-mc[s_,2].min()))
gx=np.convolve(np.pad(gx,3,mode='edge'),np.ones(7)/7,'valid')
print('mouth centre z',zc,'max half gap mm',gx.max()*1000)
def mouth_field(P):
    x,y,z=P[:,0],P[:,1],P[:,2]
    g=np.interp(x,xb,gx,left=0,right=0); d=z-zc; ad=np.abs(d); L=0.008
    t=np.clip((ad-g)/L,0,1); sm=1-(3*t*t-2*t*t*t)
    newz=np.where(ad<=g, zc+d*0.05, z-np.sign(d)*g*0.95*sm)
    wy=np.clip((-0.055-y)/0.01,0,1)
    out=np.zeros_like(P); out[:,2]=(newz-z)*wy*(g>1e-5)
    return out
for o in (face,):
    me=o.data; P=np.empty(len(me.vertices)*3,np.float32); me.vertices.foreach_get('co',P); P=P.reshape(-1,3).astype(np.float64)
    Dv=mouth_field(P); me.vertices.foreach_set('co',(P+Dv).astype(np.float32).ravel()); me.update()
    print('mouth closed, max move mm',np.abs(Dv).max()*1000)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage1_head.blend'),copy=True)
print('SAVED')
