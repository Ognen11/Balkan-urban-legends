"""Open mouth without hair next to the plates. blender -b data/s6_hair.blend --python look_jaw.py"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from jaw import jawline
import json
OPT=sys.argv[-1]
sys.argv=['x','--']; rig=bpy.data.objects['DancingLadyRig']; rig.animation_data_clear(); jawline(bpy.data.objects['Lady body'],rig)
exec(open(HERE+'/look_face.py').read().split("for o in bpy.data.objects:\n    if o.type=='MESH': o.hide_render")[0])
for o in bpy.data.objects:
    if o.type=='MESH': o.hide_render=o.name not in('Lady body','Dress','Mouth inside','Eyes','Teeth upper','Teeth lower','Tongue')+(('Hair',) if 'hair' in OPT else ())
studio(world=.7,key=2.3,fill=.6,vt='Standard'); sc=bpy.context.scene; sc.eevee.taa_render_samples=16
i=(np.arange(640)*1254/640).astype(int); L=[img.load(REF+'/02_DancingLady_Head_Left_Profile.png')[i][:,i,:3]]
from posing import turn
HAIR_='hair' in OPT
def r(n,y): express(n); [rig.pose.bones[b].matrix_basis.identity() for b in('Neck','Head')]; turn(rig,'Neck','x',24,keep=('Head',)); bpy.context.view_layer.update(); shot(f'{REN}/jl.png',HEAD,y,res=640); return img.load(f'{REN}/jl.png')[...,:3]
L+=[r('Scream',90),r('Scream',45)]; M=[img.load(REF+'/01_DancingLady_Head_Front.png')[i][:,i,:3],r('Scream',0),r('Snarl',45)]
img.save(REN+'/jl_cmp.png',np.concatenate([np.concatenate(L,1),np.concatenate(M,1)]))
