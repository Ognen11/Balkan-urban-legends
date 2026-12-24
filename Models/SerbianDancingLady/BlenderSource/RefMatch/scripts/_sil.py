import bpy, numpy as np, sys
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels)[::-1]; return a
r=load(sys.argv[-2]); f=load(sys.argv[-1])
print('sizes',r.shape,f.shape)
def sil(a):
    bg=a[5,5,:3]; d=np.abs(a[...,:3]-bg).sum(-1)>0.08; return d
R=sil(r); F=sil(f)
for row in (60,150,230,260,300,400,500,600,700,900,1100,1150,1200,1240):
    def ext(M):
        xs=np.where(M[row])[0]; return (xs.min()-627, xs.max()-627) if len(xs) else None
    print(row, 'ref',ext(R),'ours',ext(F))
rows=np.where(F.any(1))[0]; print('ours rows',rows.min(),rows.max()); rows=np.where(R.any(1))[0]; print('ref rows',rows.min(),rows.max())
