"""Puts her in the game: meshes from data/s7_rig.blend, moves from data/clip_*.npz.
blender -b data/s7_rig.blend --python scripts/export_game.py [-- other_out.glb]
The clips are written into the glb here, not by Blender: exact, and quicker than keying 247 bones."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
import json,struct,shutil
GAME=os.path.join(REPO,'Models','SerbianDancingLady'); OUT=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else os.path.join(GAME,'serbian_dancing_lady_animated.glb')
FPS=60; CLIPS=('SerbianDance','StreetWalk','StreetRun','Scream','Stare','GrabShakeEat','RoofThrow'); SHAPES=('Snarl','Scream')
KEEP={'Lady body':1,'Mouth inside':1,'Eyes':1,'Teeth upper':.25,'Teeth lower':.25,'Dress':.6,'Hair':1}   # share of triangles kept
rig=bpy.data.objects['DancingLadyRig']; rig.animation_data_clear(); [bpy.data.actions.remove(a) for a in list(bpy.data.actions)]
bpy.context.view_layer.objects.active=rig
for n,r in KEEP.items():
    o=bpy.data.objects[n]; o.hide_set(False); o.hide_viewport=False
    if o.data.shape_keys: o.data.shape_keys.animation_data_clear(); [setattr(b,'value',0) for b in o.data.shape_keys.key_blocks]
    if r<1:
        m=o.modifiers.new('slim','DECIMATE'); m.ratio=r
        with bpy.context.temp_override(object=o,active_object=o): bpy.ops.object.modifier_move_to_index(modifier='slim',index=0); bpy.ops.object.modifier_apply(modifier='slim')
    print('TRIANGLES',n,sum(len(p.vertices)-2 for p in o.data.polygons))
# glTF knows one straight colour and alpha image a material; lady_import.gd puts the second face picture back
def direct(name,socket,out='Color'):
    m=bpy.data.materials[name]; nt=m.node_tree; b=bsdf(m); t=next(n for n in nt.nodes if n.type=='TEX_IMAGE' and n.image.name.startswith({'Lady hair':'Lady_Hair','Lady face':'Lady_Face_Calm'}[name])); nt.links.new(t.outputs[out],b.inputs[socket]); return nt
direct('Lady hair','Alpha','Alpha'); direct('Lady face','Base Color')
scream=next(n.image for n in bpy.data.materials['Lady face'].node_tree.nodes if n.type=='TEX_IMAGE' and 'Scream' in n.image.name); src=bpy.path.abspath(scream.filepath); print('SCREAM FACE',src); shutil.copyfile(src,os.path.join(os.path.dirname(OUT),'Lady_Face_Scream.png'))
bpy.ops.object.select_all(action='DESELECT'); rig.hide_set(False); [o.select_set(True) for o in [rig]+[bpy.data.objects[n] for n in KEEP]]; rig.data.pose_position='REST'
bpy.ops.export_scene.gltf(filepath=OUT,use_selection=True,export_format='GLB',export_yup=True,export_apply=False,export_animations=False,export_morph=True,export_morph_normal=True,export_cameras=False,export_lights=False,export_tangents=False)
raw=open(OUT,'rb').read(); jl=struct.unpack('<I',raw[12:16])[0]; g=json.loads(raw[20:20+jl]); bl=struct.unpack('<I',raw[20+jl:24+jl])[0]; blob=bytearray(raw[28+jl:28+jl+bl])
node={n['name']:i for i,n in enumerate(g['nodes'])}; g['animations']=[]
def acc(a,typ):
    a=np.asarray(a,np.float32); blob.extend(b'\0'*(-len(blob)%4)); g['bufferViews'].append(dict(buffer=0,byteOffset=len(blob),byteLength=a.nbytes)); blob.extend(a.tobytes()); d=dict(bufferView=len(g['bufferViews'])-1,componentType=5126,count=len(a),type=typ)
    if typ=='SCALAR' and a.ndim==1: d.update(min=[float(a.min())],max=[float(a.max())])
    g['accessors'].append(d); return len(g['accessors'])-1
def quat(M): return np.array([(lambda q:(q.x,q.y,q.z,q.w))(Matrix(m.tolist()).to_quaternion()) for m in M])
B=rig.data.bones; Rl={b.name:np.array(((b.parent.matrix_local.inverted() if b.parent else Matrix())@b.matrix_local)) for b in B}
C={}
for c in CLIPS:
    z=np.load(f'{DATA}/clip_{c}.npz'); names=[str(b.name) for b in B]; d={k:z[k] for k in z.files}
    if c=='Stare':   # as long as the dance, which it stands in for once she only watches
        n=len(d['q'])-1; ix=np.arange(601)%n; d={k:(v[ix] if getattr(v,'ndim',0) and len(v)==n+1 else v) for k,v in d.items()}
    C[c]=d
moving=[i for i,n in enumerate(names) if B[n].parent and any(np.abs(d['q'][:,i]-np.eye(3)).max()>1e-4 for d in C.values())]
for c,d in C.items():
    t=acc(np.arange(len(d['q']))/FPS,'SCALAR'); A=dict(name=c,channels=[],samplers=[])
    def put(n,path,a,typ): A['samplers'].append(dict(input=t,output=acc(a,typ),interpolation='LINEAR')); A['channels'].append(dict(sampler=len(A['samplers'])-1,target=dict(node=node[n],path=path)))
    for i in moving:
        n=names[i]; q=quat(Rl[n][:3,:3]@d['q'][:,i]); s=np.cumprod(np.r_[1,np.where((q[1:]*q[:-1]).sum(1)<0,-1,1)]); put(n,'rotation',q*s[:,None],'VEC4')
    for n in('Pelvis','Jaw'): put(n,'translation',Rl[n][:3,3]+d['loc_'+n]@Rl[n][:3,:3].T,'VEC3')
    for n in('Lady body','Mouth inside'): order=g['meshes'][g['nodes'][node[n]]['mesh']]['extras']['targetNames']; assert sorted(order)==sorted(SHAPES),order; put(n,'weights',np.stack([d['face_'+k] for k in order],1).ravel(),'SCALAR')
    g['animations'].append(A)
g['buffers'][0]['byteLength']=len(blob); blob.extend(b'\0'*(-len(blob)%4)); j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
open(OUT,'wb').write(struct.pack('<III',0x46546C67,2,28+len(j)+len(blob))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(blob),0x004E4942)+bytes(blob))
print('WROTE',OUT,os.path.getsize(OUT)//1024,'KB',len(moving),'moving bones',[(c,len(d['q'])) for c,d in C.items()])
