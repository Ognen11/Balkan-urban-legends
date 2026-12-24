"""Stage 1d: smooth the nose bridge to the profile plate. The model had a knob at the brow/nasion between the eyes
(brow ~40 px proud of the photo's profile, nasion notch behind it). Same row mapping as face_fit2's profile pass,
limited to the brow-to-nose-tip rows, with a larger correction range and the lids/eyes left untouched.
blender -b data/stage1c_head.blend --python nose_fit.py -- ROOT [dry]  -> data/stage1d_head.blend"""
import bpy, sys, os, numpy as np
A=sys.argv[sys.argv.index('--')+1:]; ROOT=A[0]; DRY='dry' in A[1:]
SPX=0.000277; CZ=1.5631
def rz(z): return 627-(np.asarray(z,float)-CZ)/SPX
def mind(P,Q):
    d=np.full(len(P),9.0)
    for i in range(0,len(Q),256):
        dd=np.sqrt(((P[:,None,:]-Q[None,i:i+256,:])**2).sum(2)).min(1); d=np.minimum(d,dd)
    return d
face=bpy.data.objects['Face and neck']; me=face.data
co=np.array([v.co[:] for v in me.vertices])
REF=os.path.join(os.path.dirname(ROOT),'ModelingReferences','Bloodstained')
im=bpy.data.images.load(os.path.join(REF,'02_DancingLady_Head_Left_Profile.png')); w_,h_=im.size
pa=np.array(im.pixels[:],np.float32).reshape(h_,w_,4)[::-1,:,:3]
pbg=np.median(pa[:,:40].reshape(-1,3),0); pd=np.abs(pa-pbg).sum(2)
pedge=np.array([np.argmax(pd[y]>0.12) for y in range(h_)]).astype(float)
LM_ref=[540,552,686,738,782,802,836,884,932,978]
LM_mod=[538,550,724,778,796,822,840,914,950,1016]
mrows=np.arange(500,730)
tcol=np.interp(np.interp(mrows,LM_mod,LM_ref,left=np.nan),np.arange(h_),pedge)+93
# above the first landmark the plate's brow is covered by bangs: continue the photo's line from the nasion upward
tcol=np.where(np.isfinite(tcol),tcol,np.nan)
r2=rz(co[:,2]); y2=co[:,1]; u2=co[:,0]/SPX
mid=np.abs(co[:,0])<0.0035
my=np.full(len(mrows),np.nan)
for i,rr in enumerate(mrows):
    s=mid&(np.abs(r2-rr)<3)&(y2<-0.03)
    if s.any(): my[i]=y2[s].min()
ok=np.isfinite(my); my=np.interp(mrows,mrows[ok],my[ok])
mcol=(my-0.001)/SPX+627
# brow to nasion: the plate's edge there is lashes and bangs, so use a smooth concave curve instead of the measured
# edge: from the model's own forehead line at row 520 into the photo's nasion depth at row 578, then onto the
# measured bridge by row 605. This replaces the brow knob and the step behind it.
def ease(t): t=np.clip(t,0,1); return t*t*(3-2*t)
c520=mcol[520-500]; c605=tcol[605-500]; deep=max(c605+4,c520+24)
tc=tcol.copy()
for i,rr in enumerate(mrows):
    if rr<520: tc[i]=mcol[i]
    elif rr<578: tc[i]=c520+(deep-c520)*ease((rr-520)/58)
    elif rr<605: tc[i]=deep+(c605-deep)*ease((rr-578)/27)
tcol=tc
ty=(tcol-627)*SPX+0.001
d=ty-my
good=np.isfinite(d); d=np.interp(mrows,mrows[good],d[good])
k=np.exp(-0.5*(np.arange(-12,13)/2.5)**2); k/=k.sum(); d=np.convolve(np.pad(d,12,mode='edge'),k,'valid')
d*=np.clip((725-mrows)/25,0,1)    # brow to just above the nose tip
for rr in range(500,730,10): print('  row',rr,'model %.1f target %.1f  move back px %.1f'%((my[rr-500]-0.001)/SPX+627,tcol[rr-500] if np.isfinite(tcol[rr-500]) else -1,d[rr-500]/SPX))
if DRY: raise SystemExit
d=np.clip(d,-20*SPX,45*SPX)
dyrow=np.interp(r2,mrows,d,left=0,right=0)
eyesP=np.concatenate([np.array([v.co[:] for v in bpy.data.objects[o].data.vertices]) for o in ('Left tapered lid margins.001','Right tapered lid margins.001','Eyes')])
dl=mind(co,eyesP)
front=np.clip((-0.03-y2)/0.015,0,1)
dy=dyrow*np.exp(-(u2/48)**2)*front*np.clip((dl-0.003)/0.006,0,1)
co[:,1]+=dy
for v,p in zip(me.vertices,co): v.co=p
me.update()
print('nose bridge moved, max mm %.2f'%(np.abs(dy).max()*1000))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage1d_head.blend'),copy=True)
print('DONE')
