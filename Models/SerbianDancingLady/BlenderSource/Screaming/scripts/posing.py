"""Pose her with plain world axes: x to her left, y backwards, z up. turn('Neck','x',20) nods forward."""
import bpy, math
from mathutils import Matrix, Vector
def rest(rig):
    for pb in rig.pose.bones: pb.rotation_mode='QUATERNION'; pb.matrix_basis.identity()
def turn(rig,name,axis,deg,keep=()):
    """Turn a bone about a world axis through its head; bones in keep hold their direction."""
    bpy.context.view_layer.update(); pb=rig.pose.bones[name]; ks={k:rig.pose.bones[k].matrix.copy() for k in keep}; h=pb.matrix.translation.copy(); ax=Vector({'x':(1,0,0),'y':(0,1,0),'z':(0,0,1)}[axis]) if isinstance(axis,str) else Vector(axis)
    pb.matrix=Matrix.Translation(h)@Matrix.Rotation(math.radians(deg),4,ax)@Matrix.Translation(-h)@pb.matrix; bpy.context.view_layer.update()
    for k,m in ks.items(): b=rig.pose.bones[k]; t=b.matrix.translation.copy(); b.matrix=Matrix.Translation(t)@m.to_3x3().to_4x4(); bpy.context.view_layer.update()
def twist(rig,name,deg): b=rig.pose.bones[name]; turn(rig,name,(b.tail-b.head).normalized(),deg)
FN=('Index','Middle','Ring','Little')
def fingers(rig,s,curl,close=0.,thumb=None):
    """curl 0 flat .. 1 fist; close brings the fingers together (1) from their spread rest pose."""
    bpy.context.view_layer.update(); P=lambda n:rig.pose.bones[n+'.'+s]; hd=P('Hand').matrix.translation.copy(); a=P('Index1').matrix.translation-hd; b=P('Little1').matrix.translation-hd; n=a.cross(b).normalized()*(1 if s=='L' else -1); mid=(P('Middle1').tail-P('Middle1').head).normalized(); side=n.cross(mid).normalized()
    for f in FN:
        d=(P(f+'1').tail-P(f+'1').head).normalized(); e=d-n*d.dot(n); g=math.degrees(e.angle(mid))*(1 if e.cross(mid).dot(n)>0 else -1); turn(rig,f+'1.'+s,n,g*close)
        for j,k in((1,52),(2,78),(3,50)): turn(rig,f'{f}{j}.{s}',side,PALM*k*curl*(1+.10*FN.index(f)))
    for j,k in((1,14),(2,26),(3,34)): turn(rig,f'Thumb{j}.{s}',side.lerp(mid,.35).normalized(),PALM*k*(curl if thumb is None else thumb))
PALM=1
def plate_pose(rig,neck=30):
    """The stance of plates 03 and 04: arms held off the body, backs of the hands forward, head thrust out."""
    for s,g in(('L',1),('R',-1)): turn(rig,'Clavicle.'+s,'y',5*g); turn(rig,'UpperArm.'+s,'y',-9*g,); twist(rig,'UpperArm.'+s,6*g); twist(rig,'Forearm.'+s,18*g); twist(rig,'Hand.'+s,12*g); fingers(rig,s,.35,.7)
    turn(rig,'Neck','x',neck,keep=('Head',))
