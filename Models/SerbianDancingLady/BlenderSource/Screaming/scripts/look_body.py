"""Whole-body renders framed like plates 03 and 04, screaming; exec'd or run alone."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)) if '__file__' in dir() else '')
from common import *
src=open(HERE+'/look_face.py').read().split("for o in bpy.data.objects:\n    if o.type=='MESH': o.hide_render")[0]; exec(src)
SHOW=('Lady body','Mouth inside','Eyes','Teeth upper','Teeth lower','Dress','Hair')
for o in bpy.data.objects:
    if o.type=='MESH': o.hide_render=o.name not in SHOW
studio(world=.75,key=2.6,fill=.8,vt='Standard'); from posing import *
plate_pose(rig); express('Scream')
for y,n in((0,'f'),(90,'s'),(180,'b'),(35,'q')): shot(f'{REN}/body_{n}.png',BODY,y)
a=[img.load(REF+'/03_DancingLady_Body_Front.png')[:,330:920]]+[img.load(f'{REN}/body_f.png')[:,330:920],img.load(REF+'/04_DancingLady_Body_Left_Profile.png')[:,400:850],img.load(f'{REN}/body_s.png')[:,400:850],img.load(f'{REN}/body_b.png')[:,330:920],img.load(f'{REN}/body_q.png')[:,330:920]]
img.save(REN+'/body_cmp.png',np.concatenate(a,1))
