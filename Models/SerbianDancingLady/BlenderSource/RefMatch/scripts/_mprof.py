import bpy, numpy as np
im=bpy.data.images.load(r"C:\Users\ognje\Documents\balkan-urban-legends\Models\SerbianDancingLady\BlenderSource\ModelingReferences\Bloodstained\02_DancingLady_Head_Left_Profile.png")
w,h=im.size; a=np.array(im.pixels[:],np.float32).reshape(h,w,4)[::-1,:,:3]
bg=np.median(a[:,:40].reshape(-1,3),0); d=np.abs(a-bg).sum(2)
e=np.array([np.argmax(d[y]>0.12) for y in range(h)])
print(' '.join('%d:%d'%(r,e[r]) for r in range(560,1100,6)))
f=bpy.data.objects['Face and neck']; co=np.array([v.co[:] for v in f.data.vertices])
SPX=0.000277; CZ=1.5631
mid=np.abs(co[:,0])<0.0035
rr=627-(co[:,2]-CZ)/SPX; yy=627+(co[:,1]-0.001)/SPX
out=[]
for r in range(480,1100,4):
    s=mid&(np.abs(rr-r)<3)&(co[:,1]<0)
    out.append('%d:%d'%(r,yy[s].min()) if s.any() else '%d:-'%r)
print('MODEL',' '.join(out))
