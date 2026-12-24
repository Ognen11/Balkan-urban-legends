import bpy, numpy as np
im=bpy.data.images.load(r"C:\Users\ognje\Documents\balkan-urban-legends\Models\SerbianDancingLady\BlenderSource\ModelingReferences\Bloodstained\01_DancingLady_Head_Front.png")
w,h=im.size; a=np.array(im.pixels[:],np.float32).reshape(h,w,4)[::-1,:,:3]; L=a.mean(2)
k=np.ones(5)/5
for r in range(700,1121,10):
    l=np.convolve(L[r],k,'same'); c=633
    i=c
    while i>0 and l[i]>0.38: i-=1
    j=c
    while j<w-1 and l[j]>0.38: j+=1
    print('row',r,'skin cols',i,j,'w',j-i)
print('center column lum rows 960..1080:',' '.join('%d:%.2f'%(r,L[r,620:645].mean()) for r in range(960,1081,6)))
