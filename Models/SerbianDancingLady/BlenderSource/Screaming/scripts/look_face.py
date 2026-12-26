"""Clay renders of the three expressions against the plates; exec'd by stage 2 or run on its own."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)) if '__file__' in dir() else '')
from common import *
import json
hi=bpy.data.objects.get('Lady body') or bpy.data.objects['Body L2']; rig=bpy.data.objects['DancingLadyRig']; rig.data.pose_position='POSE'; J=json.loads(rig['jaw_poses'])
if rig.animation_data: rig.animation_data.action=None
for pb in rig.pose.bones: pb.matrix_basis.identity()
def express(name,k=1.0):
    for o in bpy.data.objects:
        if o.type=='MESH' and o.data.shape_keys:
            for b in o.data.shape_keys.key_blocks[1:]: b.value=k if b.name==name else 0
    for m in bpy.data.materials:
        if m.use_nodes and 'scream' in m.node_tree.nodes: m.node_tree.nodes['scream'].inputs[0].default_value={'Scream':1,'Snarl':.6}.get(name,0)*k
    d,t=J.get(name,(0,(0,0,0))); pb=rig.pose.bones['Jaw']; pb.rotation_mode='QUATERNION'
    R=pb.bone.matrix_local; pb.matrix_basis=R.inverted()@Matrix.Translation(Vector(pb.bone.head_local)+Vector(t)*k)@Matrix.Rotation(math.radians(d*k),4,'X')@Matrix.Translation(-pb.bone.head_local)@R; bpy.context.view_layer.update()
for o in bpy.data.objects:
    if o.type=='MESH': o.hide_render=o.name not in(hi.name,'Hair','Dress','Mouth inside','Eyes','Teeth upper','Teeth lower','Tongue')
studio(world=.7,key=2.3,fill=.6,vt='Standard')
ims=[]
for n,pl in(('Neutral',DATA+'/plate_neutral.png'),('Snarl',DATA+'/plate_snarl.png'),('Scream',REF+'/01_DancingLady_Head_Front.png')):
    express(n); shot(f'{REN}/face_{n}.png'); a=img.load(pl); b=img.load(f'{REN}/face_{n}.png'); ims.append(np.concatenate([a[250:1200,300:964],b[250:1200,300:964]],1))
shot(f'{REN}/face_side.png',HEAD,90); shot(f'{REN}/face_34.png',HEAD,35)
img.save(REN+'/face_cmp.png',img.hstack(*ims))
s=img.load(REF+'/02_DancingLady_Head_Left_Profile.png'); b=img.load(REN+'/face_side.png'); b2=np.full_like(s,.4); b2[:, :1254-113]=b[:,113:]
img.save(REN+'/face_cmp_side.png',img.hstack(s,b2,img.load(REN+'/face_34.png')))
