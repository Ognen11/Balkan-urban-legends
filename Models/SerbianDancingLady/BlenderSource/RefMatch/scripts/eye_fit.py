"""Stage 1c: reshape the eye openings to plate 01 (front). The model's eyes were long almond shapes with the outer
corners 15 px too high and the right inner corner 10 px too close to the nose; the photo's eyes are rounder with
lower outer corners. A local 2D thin-plate warp (x and z only) moves the lid edges, corners, lid margins and the
eye surface together; a ring of fixed points around each eye keeps brows, nose and cheeks in place.
blender -b data/stage1b_head.blend --python eye_fit.py -- ROOT   -> data/stage1c_head.blend
Landmarks are plate-01 pixels (col,row): model position measured on the render -> position in the photo."""
import bpy, sys, os, math, numpy as np
ROOT=sys.argv[sys.argv.index('--')+1:][0]
SPX=0.000277; CX=-0.0014; CZ=1.5631
def w2p(x,z): return (x-CX)/SPX+627, 627-(z-CZ)/SPX
PAIRS={  # her right eye (image left, x<0)
 'R':[((448,541),(456,556)),((470,534),(472,544)),((500,533),(502,535)),((530,534),(530,538)),((550,539),(548,547)),
      ((570,561),(561,562)),((470,554),(472,564)),((500,567),(500,570)),((530,567.5),(530,569)),((550,564),(548,566))],
       # her left eye (image right, x>0)
 'L':[((697,560),(694,562)),((723.5,538),(722,541)),((748.5,534),(748,534)),((773.5,535),(772,534)),((798.5,538),(797,541)),
      ((811,542),(816,551)),((723.5,566),(722,569)),((748.5,570),(748,572)),((773.5,567.5),(772,572)),((798.5,556),(797,566))]}
CEN={'R':(509,552),'L':(755,553)}; AX=(100,58)       # fixed ring (ellipse semi-axes, px) around each eye
src=[];dst=[]
for k,pp in PAIRS.items():
    for s,d in pp: src.append(s); dst.append(d)
    cx,cy=CEN[k]
    for a in np.linspace(0,2*math.pi,24,endpoint=False):
        p=(cx+AX[0]*math.cos(a),cy+AX[1]*math.sin(a)); src.append(p); dst.append(p)
src=np.array(src,float); dst=np.array(dst,float)
def U(rr): return np.where(rr>0,rr*rr*np.log(np.maximum(rr,1e-9)),0)
N=len(src); K=U(np.sqrt(((src[:,None]-src[None])**2).sum(2)))
Pm=np.hstack([np.ones((N,1)),src]); A=np.zeros((N+3,N+3)); A[:N,:N]=K+np.eye(N)*0.5; A[:N,N:]=Pm; A[N:,:N]=Pm.T
rhs=np.zeros((N+3,2)); rhs[:N]=dst-src; W=np.linalg.solve(A,rhs)
def tps(q):
    k=U(np.sqrt(((q[:,None]-src[None])**2).sum(2)))
    return k@W[:N]+np.hstack([np.ones((len(q),1)),q])@W[N:]
print('controls',N,'max residual px %.2f'%np.abs(tps(src)-(dst-src)).max())
def inside(q):
    w=np.zeros(len(q))
    for k,(cx,cy) in CEN.items():
        r=np.sqrt(((q[:,0]-cx)/AX[0])**2+((q[:,1]-cy)/AX[1])**2)
        w=np.maximum(w,np.clip((1.0-r)/0.25,0,1))
    return w*w*(3-2*w)
for name in ('Face and neck','Eyes','Left tapered lid margins.001','Right tapered lid margins.001'):
    o=bpy.data.objects[name]; me=o.data; mw=o.matrix_world; mi=mw.inverted()
    P=np.array([(mw@v.co)[:] for v in me.vertices])
    c,r=w2p(P[:,0],P[:,2]); q=np.stack([c,r],1)
    wf=inside(q)*np.clip((-0.02-P[:,1])/0.01,0,1)      # front of the face only (not the back of the skull)
    sel=wf>0
    d=np.zeros((len(P),2)); d[sel]=tps(q[sel])*wf[sel,None]
    P[:,0]+=d[:,0]*SPX; P[:,2]-=d[:,1]*SPX
    for v,p in zip(me.vertices,P): v.co=mi@__import__('mathutils').Vector(p)
    me.update()
    print('moved',name,int(sel.sum()),'verts, max %.1f px'%np.abs(d).max())
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage1c_head.blend'),copy=True)
print('DONE')
