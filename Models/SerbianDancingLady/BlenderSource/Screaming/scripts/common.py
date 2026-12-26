"""Shared by the Screaming build stages: paths, plate framing, mesh access, plate-framed renders."""
import bpy, os, sys, math, numpy as np
from mathutils import Vector, Matrix
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.dirname(HERE); BS=os.path.dirname(ROOT)
REPO=os.path.normpath(os.path.join(BS,'..','..','..')); REF=os.path.join(BS,'ModelingReferences','Screaming')
DATA=os.path.join(ROOT,'data'); REN=os.path.join(ROOT,'renders'); TEX=os.path.join(ROOT,'textures')
BUNDLE=os.path.join(REPO,'Models','CharacterRemake','BlenderSource','ThirdParty','human_base_meshes_bundle.blend')
sys.path.insert(0,HERE); sys.path.insert(1,os.path.join(BS,'RefMatch','scripts'))
import img
EYE_Z=1.586
# metres per pixel and the world point at the middle of each plate
HEAD=dict(spx=0.000277,cx=-0.0014,cz=EYE_Z-(627-483)*0.000277)
BODY=dict(spx=0.001408,cx=0.0,cz=0.873)
def ss(a,b,x):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def co(o,key=None):
    d=o.data.vertices if key is None else o.data.shape_keys.key_blocks[key].data
    a=np.empty(len(d)*3); d.foreach_get('co',a); return a.reshape(-1,3)
def setco(o,P,key=None):
    d=o.data.vertices if key is None else o.data.shape_keys.key_blocks[key].data
    d.foreach_set('co',np.asarray(P,np.float32).ravel()); o.data.update()
def edges(me):
    a=np.empty(len(me.edges)*2,int); me.edges.foreach_get('vertices',a); return a.reshape(-1,2)
def weights(o):
    W=np.zeros((len(o.data.vertices),len(o.vertex_groups)))
    for v in o.data.vertices:
        for g in v.groups: W[v.index,g.group]=g.weight
    return W,[g.name for g in o.vertex_groups]
def set_weights(o,W,names,limit=4):
    o.vertex_groups.clear()
    W=np.where(W<np.sort(W,1)[:,-min(limit,W.shape[1])][:,None],0,W); W=W/np.maximum(W.sum(1,keepdims=True),1e-9)
    for i,n in enumerate(names):
        g=o.vertex_groups.new(name=n)
        for v in np.where(W[:,i]>0.003)[0]: g.add([int(v)],float(W[v,i]),'REPLACE')
class Smooth:
    """Averages values over mesh neighbours."""
    def __init__(s,me):
        E=edges(me); s.a=np.r_[E[:,0],E[:,1]]; s.b=np.r_[E[:,1],E[:,0]]; s.n=len(me.vertices); s.d=np.maximum(np.bincount(s.a,minlength=s.n),1)
    def __call__(s,X,it=1,free=None,k=1.0):
        X=np.array(X,float); one=X.ndim==1
        if one: X=X[:,None]
        for _ in range(it):
            A=np.stack([np.bincount(s.a,X[s.b,c],s.n) for c in range(X.shape[1])],1)/s.d[:,None]
            Y=X+(A-X)*k; X=Y if free is None else np.where(free[:,None],Y,X)
        return X[:,0] if one else X
def tps(A,B,reg=1e-8):
    """2-D thin plate spline A->B; returns f(xz)->displacement."""
    A=np.asarray(A,float);B=np.asarray(B,float)
    K=lambda U,V:(lambda r:r*np.log(r+1e-12))(((U[:,None]-V[None])**2).sum(2))
    n=len(A);Q=np.c_[np.ones(n),A];M=np.block([[K(A,A)+reg*np.eye(n),Q],[Q.T,np.zeros((3,3))]]);C=np.linalg.solve(M,np.r_[B-A,np.zeros((3,B.shape[1]))])
    return lambda P:K(P,A)@C[:n]+np.c_[np.ones(len(P)),P]@C[n:]
def px2w(p,v=HEAD):
    p=np.asarray(p,float); return np.stack([v['cx']+(p[:,0]-627)*v['spx'],v['cz']-(p[:,1]-627)*v['spx']],1)
def w2px(xz,v=HEAD):
    return np.stack([627+(xz[:,0]-v['cx'])/v['spx'],627-(xz[:,1]-v['cz'])/v['spx']],1)
def mat(name,color=(.8,.8,.8),rough=.6,spec=.3,**k):
    m=bpy.data.materials.get(name) or bpy.data.materials.new(name); m.use_nodes=True
    b=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); b.inputs['Base Color'].default_value=(*color,1); b.inputs['Roughness'].default_value=rough; b.inputs['Specular IOR Level'].default_value=spec
    return m
def bsdf(m): return next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
def studio(world=1.6,key=2.4,fill=1.1,vt='AgX'):
    sc=bpy.context.scene; sc.render.engine='BLENDER_EEVEE'; sc.eevee.taa_render_samples=48
    try: sc.view_settings.view_transform=vt
    except TypeError: pass
    for o in list(bpy.data.objects):
        if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
    w=bpy.data.worlds.get('studio') or bpy.data.worlds.new('studio'); sc.world=w; w.use_nodes=True
    bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(.12,.12,.135,1); bg.inputs[1].default_value=world
    global LI; LI=[]
    for rot,e in (((72,0,-18),key),((80,0,35),fill)):
        d=bpy.data.lights.new('sun','SUN'); d.energy=e; d.angle=.6; o=bpy.data.objects.new('sun',d); sc.collection.objects.link(o); LI.append((o,[math.radians(a) for a in rot]))
    cd=bpy.data.cameras.new('cam'); cd.type='ORTHO'; cd.clip_end=50; c=bpy.data.objects.new('cam',cd); sc.collection.objects.link(c); sc.camera=c
def shot(path,v=HEAD,yaw=0,res=1254,cy=0.0,crop=1.0,pitch=0):
    """Render framed like a plate. yaw 90 looks at her left side (nose to the left)."""
    sc=bpy.context.scene; c=sc.camera; a=math.radians(yaw); p=math.radians(pitch)
    c.data.ortho_scale=1254*v['spx']*crop; sc.render.resolution_x=sc.render.resolution_y=res; sc.render.resolution_percentage=100
    cx=v['cx']; d=5
    c.location=(cx*math.cos(a)+d*math.sin(a)*math.cos(p)-cy*0,cy+cx*math.sin(a)-d*math.cos(a)*math.cos(p),v['cz']+d*math.sin(p)); c.rotation_euler=(math.radians(90)-p,0,a)
    for o,r in LI: o.rotation_euler=(r[0],r[1],r[2]+a)
    sc.render.image_settings.file_format='PNG'; sc.render.filepath=path; bpy.ops.render.render(write_still=True); return path
