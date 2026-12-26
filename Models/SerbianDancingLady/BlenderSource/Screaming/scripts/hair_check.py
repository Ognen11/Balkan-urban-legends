"""How much hair is inside her body or dress. blender -b data/s7_rig.blend --python hair_check.py -- <clip> [frames] ; also writes data/shell.npz, the body surface the hair physics slides on."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import film
from film import *
from mathutils.bvhtree import BVHTree
dg=lambda:bpy.context.evaluated_depsgraph_get()
def ev(o):
    e=o.evaluated_get(dg()); m=e.to_mesh(); p=np.empty(len(m.vertices)*3); m.vertices.foreach_get('co',p); f=[tuple(q.vertices) for q in m.polygons]; e.to_mesh_clear(); return p.reshape(-1,3)@np.array(o.matrix_world)[:3,:3].T+np.array(o.matrix_world)[:3,3],f
B=[bpy.data.objects[n] for n in('Lady body','Dress')]; hr=bpy.data.objects['Hair']
def depth(H,parts):
    """Depth under the surface for each hair point, 0 outside. Inside = the surfaces wind around the point more than half, which open edges do not fool."""
    d=np.full(len(H),9.); sus=np.zeros(len(H),bool); T=[]
    for P,F in parts:
        t=BVHTree.FromPolygons(P.tolist(),F); T.append(P[np.array([[f[0],f[i],f[i+1]] for f in F for i in range(1,len(f)-1)])])
        for i,h in enumerate(H):
            v=Vector(h); c,n,_,l=t.find_nearest(v); d[i]=min(d[i],l); sus[i]|=(v-c).dot(n)<0
    ix=np.where(sus&(d>.005))[0]; V=np.concatenate(T).astype(np.float32); w=np.zeros(len(H)); H=H.astype(np.float32)
    for i in ix:
        a,b,c=[V[:,k]-H[i] for k in range(3)]; la,lb,lc=[np.sqrt((x*x).sum(1)) for x in(a,b,c)]; w[i]=np.arctan2((a*np.cross(b,c)).sum(1),la*lb*lc+(a*b).sum(1)*lc+(b*c).sum(1)*la+(c*a).sum(1)*lb).sum()/(2*np.pi)
    return np.where(w>.5,d,0)
rng=np.random.default_rng(1); n=len(hr.data.vertices); pick=np.sort(rng.choice(n,min(n,2500),False)); W,N=weights(hr); lead=np.array(N)[W.argmax(1)][pick]
A=sys.argv[sys.argv.index('--')+1:]
film_rest=[ev(o) for o in B]; rig.data.pose_position='REST'; bpy.context.view_layer.update(); R=[ev(o) for o in B]; H0_=ev(hr)[0][pick]; base=depth(H0_,R); below=H0_[:,2]<1.50
print('triangles',[len(f) for _,f in R]); print('rest: inside >5 mm',int((base[below]>.005).sum()),'of',int(below.sum()))
# the surface for the physics: evenly thinned points of body and dress with outward normals and their bones
if A[0]=='shell':
    pts=[];nor=[];wt=[]
    for o,(P,F) in zip(B,R):
        fa=np.array([f[:3] for f in F]); c=P[fa].mean(1); nn=np.cross(P[fa[:,1]]-P[fa[:,0]],P[fa[:,2]]-P[fa[:,0]]); nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-12); w_,nm=weights(o); w_=w_/np.maximum(w_.sum(1,keepdims=True),1e-9); fw=w_[fa].mean(1); k=(c[:,2]>.86)&(c[:,2]<1.47)&(np.abs(c[:,0])<.62); c,nn,fw=c[k],nn[k],fw[k]
        _,u=np.unique(np.floor(c/.022).astype(int),axis=0,return_index=True); full=np.zeros((len(u),len(names)))
        for j,q in enumerate(nm):
            if q in names: full[:,names.index(q)]+=fw[u][:,j]
        pts.append(c[u]); nor.append(nn[u]); wt.append(full)
    pts,nor,wt=map(np.concatenate,(pts,nor,wt)); TR=[BVHTree.FromPolygons(P.tolist(),F) for P,F in R]; keep=np.array([all(t.ray_cast(Vector(a+b*.002),Vector(b),.035)[0] is None for t in TR) for a,b in zip(pts,nor)]); pts,nor,wt=pts[keep],nor[keep],wt[keep]      # only the outermost layer
    np.savez(DATA+'/shell.npz',p=pts,n=nor,w=wt); print('shell points',len(pts))
    sys.exit()
rig.data.pose_position='POSE'
for clip in A[0].split(','):
    z=np.load(f'{DATA}/clip_{clip}.npz'); c={k:z[k] for k in z.files}; L=len(c['q']); fr=[int(x) for x in A[1].split(',')] if len(A)>1 and '=' not in A[1] else np.linspace(0,L-1,int(opt.get('n',6))).astype(int); tot=[];worst=[];who={}
    for f in fr:
        pose(c,f); bpy.context.view_layer.update(); d=depth(ev(hr)[0][pick],[ev(o) for o in B]); bad=(d>.005)&(base<=.005)&below; tot.append(100*bad.sum()/below.sum()); worst.append(d[bad].max()*100 if bad.any() else 0)
        for q in lead[bad]: who[q]=who.get(q,0)+1
    print('CLIP',clip,'hair inside % by frame',np.round(tot,1),'mean %.2f'%np.mean(tot),'deepest cm',np.round(worst,1)); print('   most in',sorted(who.items(),key=lambda x:-x[1])[:8])
