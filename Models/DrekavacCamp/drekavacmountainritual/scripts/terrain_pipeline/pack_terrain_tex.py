import numpy as np, cv2, os
P='/home/claude/ognen11/balkan-urban-legends/'
OUT=P+'Models/DrekavacCamp/drekavacmountainritual/textures/terrain/'
PAL=P+'Models/DrekavacCamp/drekavacoldbigruin/textures/'
def rd(p,gray=False):
    im=cv2.imread(p, cv2.IMREAD_GRAYSCALE if gray else cv2.IMREAD_COLOR)
    assert im is not None,p
    if im.shape[0]!=1024: im=cv2.resize(im,(1024,1024),interpolation=cv2.INTER_AREA)
    return im
def height_from(albedo,blur=3):
    g=cv2.cvtColor(albedo,cv2.COLOR_BGR2GRAY).astype(np.float32)
    lo=cv2.GaussianBlur(g,(0,0),40); d=g-lo; d=cv2.GaussianBlur(d,(0,0),blur)
    d=(d-d.min())/(d.max()-d.min()+1e-6); return (d*255).astype(np.uint8)
def save(name,albedo,height,normal,rough):
    rgba=np.dstack([albedo,height]); cv2.imwrite(OUT+name+'_albedo_height.png',rgba)
    nr=np.dstack([normal,rough]); cv2.imwrite(OUT+name+'_normal_roughness.png',nr)
sets={
 'mtn_mossy_rock':(PAL+'mossy_rock/mossy_rock_diff_1k.jpg',None,PAL+'mossy_rock/mossy_rock_nor_gl_1k.jpg',('arm',PAL+'mossy_rock/mossy_rock_arm_1k.jpg')),
 'mtn_moss':(PAL+'Moss002/Moss002_1K-JPG_Color.jpg',None,PAL+'Moss002/Moss002_1K-JPG_NormalGL.jpg',('r',PAL+'Moss002/Moss002_1K-JPG_Roughness.jpg')),
 'mtn_scree':(P+'Textures/ground/River/dry_river_pebbles_diff_1k.jpg',P+'Textures/ground/River/dry_river_pebbles_disp_1k.jpg',P+'Textures/ground/River/dry_river_pebbles_nor_gl_1k.png',('r',P+'Textures/ground/River/dry_river_pebbles_rough_1k.png')),
 'mtn_dead_leaves':(P+'Textures/ground/forest_leaves_02_diff_1k.jpg',P+'Textures/ground/forest_leaves_02_disp_1k.jpg',P+'Textures/ground/forest_leaves_02_nor_gl_1k.jpg',('arm',P+'Textures/ground/forest_leaves_02_arm_1k.jpg')),
 'mtn_ancient_paving':(PAL+'monastery_stone_floor/monastery_stone_floor_diff_1k.jpg',None,PAL+'monastery_stone_floor/monastery_stone_floor_nor_gl_1k.jpg',('arm',PAL+'monastery_stone_floor/monastery_stone_floor_arm_1k.jpg')),
}
for name,(alb,hgt,nor,(rk,rp)) in sets.items():
    a=rd(alb); h=rd(hgt,True) if hgt else height_from(a); n=rd(nor)
    if rk=='arm': r=rd(rp)[:,:,1]   # BGR: G channel = roughness
    else: r=rd(rp,True)
    save(name,a,h,n,r); print(name,a.shape)
