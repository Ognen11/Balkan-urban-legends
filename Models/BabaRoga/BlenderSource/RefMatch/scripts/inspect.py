import bpy, json, sys
out = sys.argv[sys.argv.index("--")+1]
objs=[]
for o in bpy.data.objects:
    d={"name":o.name,"type":o.type,"loc":[round(v,3) for v in o.matrix_world.translation],"rot":[round(v,3) for v in o.rotation_euler],"dims":[round(v,3) for v in o.dimensions],"parent":o.parent.name if o.parent else None,"hide":o.hide_render}
    if o.type=='MESH':
        d["verts"]=len(o.data.vertices); d["mods"]=[(m.type,m.name) for m in o.modifiers]; d["mats"]=[m.name for m in o.data.materials if m]
        d["vgroups"]=len(o.vertex_groups); d["shapekeys"]=[k.name for k in o.data.shape_keys.key_blocks] if o.data.shape_keys else []
    if o.type=='EMPTY':
        d["empty"]=o.empty_display_type; d["img"]=o.data.name if o.data else None
    if o.type=='ARMATURE':
        d["bones"]=[b.name for b in o.data.bones]
        d["pose_pos"]=o.data.pose_position
    objs.append(d)
res={"version":bpy.app.version_string,"objects":objs,"images":[(i.name,i.filepath,list(i.size)) for i in bpy.data.images],"actions":[a.name for a in bpy.data.actions],"engine":bpy.context.scene.render.engine,"collections":[c.name for c in bpy.data.collections]}
json.dump(res, open(out,"w"), indent=1)
