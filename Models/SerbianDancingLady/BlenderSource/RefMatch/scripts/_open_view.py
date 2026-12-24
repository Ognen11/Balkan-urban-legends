# GUI helper: rest pose, material preview, view framed on the Lady's head
import bpy
from mathutils import Vector, Quaternion
def setup():
    rig=bpy.data.objects.get('DancingLadyRig')
    if rig and rig.animation_data: rig.animation_data.action=None
    if rig:
        for pb in rig.pose.bones: pb.matrix_basis.identity()
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type=='VIEW_3D':
                sp=area.spaces.active; sp.shading.type='MATERIAL'; sp.overlay.show_overlays=False
                r=sp.region_3d; r.view_location=Vector((0,0,1.56)); r.view_distance=0.9
                r.view_rotation=Quaternion((0.7071,0.7071,0,0))
                r.view_perspective='PERSP'
    return None
bpy.app.timers.register(setup,first_interval=1.5)
