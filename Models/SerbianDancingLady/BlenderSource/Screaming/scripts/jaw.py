"""The open mouth's jawline: a bone edge from chin to ear with the neck set back behind it, traced from plate 02.
Changes only the Scream shape (and part of it for Snarl), so the closed face stays as it is."""
from common import *
import json
from raster import raster,blur
# profile column (render framing), row, half-width in pixels along the lower edge of the jaw
EDGE=np.array([(436,1160,0),(515,1146,66),(583,1097,116),(642,1020,166),(701,940,206),(738,850,240),(745,715,262)],float)
def bone(o,rig,name):
    W,N=weights(o); J=W[:,N.index('Jaw')]/np.maximum(W.sum(1),1e-9); d,t=json.loads(rig['jaw_poses'])[name]; a=math.radians(d); h=np.array(rig.data.bones['Jaw'].head_local); R=np.array([[1,0,0],[0,math.cos(a),-math.sin(a)],[0,math.sin(a),math.cos(a)]]); return (1-J)[:,None,None]*np.eye(3)+J[:,None,None]*R,J[:,None]*(h-R@h+np.array(t))
def jawline(o,rig,k=1.0,snarl=.45):
    A,b=bone(o,rig,'Scream'); D=co(o,'Scream'); S=np.einsum('nij,nj->ni',A,D)+b; s=HEAD['spx']; sm=Smooth(o.data)
    q=np.stack([S[:,0]/s,(S[:,1]-HEAD['cx'])/s+627,483-(S[:,2]-EYE_Z)/s],1); near=(q[:,2]>640)&(q[:,2]<1350)&(np.abs(q[:,0])<330)&(q[:,1]<980)&(q[:,1]>380)
    # signed distance from the edge in profile: positive under and behind the jaw
    t=np.linspace(0,1,240); E=np.stack([np.interp(t*(len(EDGE)-1),np.arange(len(EDGE)),EDGE[:,i]) for i in range(3)],1); g=np.gradient(E[:,:2],axis=0); nrm=np.stack([-g[:,1],g[:,0]],1); nrm/=np.linalg.norm(nrm,axis=1,keepdims=True)
    ix=np.where(near)[0]; df=q[ix][:,None,1:]-E[None,:,:2]; j=(df**2).sum(2).argmin(1); sd=(df[np.arange(len(ix)),j]*nrm[j]).sum(1); d=np.full(len(q),-999.); d[ix]=sd; hw=np.zeros(len(q)); hw[ix]=E[j,2]
    skin_=near&(d>-900)
    fade=np.maximum(ss(1120,1080,q[:,2]),ss(310,190,np.abs(q[:,0])))*ss(1345,1290,q[:,2])*ss(930,800,q[:,1])*ss(690,760,q[:,2]); under=ss(2,20,d)*fade*skin_*k
    # neck: an ellipse whose front runs down from where the plate's throat meets the jaw
    fr=np.interp(q[:,2],[700,900,1000,1095,1150,1200,1250,1300],[640,612,590,576,552,500,418,380]); cy=775.; ax=np.interp(q[:,2],[760,1000,1095,1150,1200,1250,1300],[172,146,150,172,245,400,650]); v=np.stack([q[:,0]/ax,(q[:,1]-cy)/(cy-fr)],1); r=np.linalg.norm(v,axis=1); out=np.maximum(1,r); T=q.copy(); T[:,0]=q[:,0]/out; T[:,1]=cy+(q[:,1]-cy)/out; T[:,2]-=24*np.exp(-np.maximum(d-20,0)/45)*ss(740,600,q[:,1])*ss(1170,1110,q[:,2])
    Q=q+(T-q)*under[:,None]
    free=under>.03; Q=sm(Q,8,free)
    # the edge itself: brought to the plate's width and drawn out a little
    e=np.exp(-(np.minimum(d+4,0)/120)**2-(np.maximum(d+4,0)/9)**2)*fade*skin_*k*ss(16,60,np.abs(q[:,0])); outer=ss(.35,.75,np.abs(q[:,0])/np.maximum(hw,40)); Q[:,0]+=np.sign(q[:,0])*e*outer*np.clip(hw-np.abs(q[:,0]),0,48); Q[:,2]+=np.exp(-((d+6)/16)**2)*fade*skin_*k*2*ss(740,640,q[:,1])
    seam=(np.abs(d+2)<46)&(fade>.02)&skin_&(np.abs(q[:,0])>40); Q=sm(Q,2,seam); low=(under>.02)&(d>26); Q=sm(Q,60,low)
    lump=(q[:,2]>1110)&(q[:,2]<1290)&(q[:,1]>395)&(q[:,1]<660)&(d>9)&skin_; Q=sm(Q,150,lump)      # loose skin where the throat folds under the chin
    hol=np.exp(-((q[:,1]-590)/75)**2-((q[:,2]-800)/120)**2)*ss(130,190,np.abs(q[:,0]))*skin_*k; Q[:,0]-=np.sign(q[:,0])*15*sm(hol,6)
    # hollow from under the cheekbone down beside the mouth, as in plate 01
    ax_=np.abs(q[:,0]); dent=np.exp(-((ax_-(232-.30*(q[:,2]-640)))/36)**2)*ss(600,700,q[:,2])*ss(1040,880,q[:,2])*ss(700,600,q[:,1])*skin_*k; dent=sm(dent,3); Q[:,0]-=np.sign(q[:,0])*11*dent; Q[:,1]+=9*dent
    u=np.clip((q[:,2]-820)/380,0,1); cord=np.exp(-((q[:,1]-(790-250*u))/15)**2)*ss(820,900,q[:,2])*ss(1270,1180,q[:,2])*ss(24,60,d)*skin_*k; Q[:,0]+=np.sign(q[:,0])*13*sm(cord,1)*ss(20,60,np.abs(q[:,0])); mv=(Q-q)*s; mv[:,2]*=-1; mv[~near]=0
    setco(o,D+np.linalg.solve(A,mv[...,None])[...,0],'Scream'); An,_=bone(o,rig,'Snarl'); setco(o,co(o,'Snarl')+np.linalg.solve(An,snarl*mv[...,None])[...,0],'Snarl'); print('jawline: moved',int((np.abs(mv).max(1)>.0005).sum()),'points, most mm',round(float(np.linalg.norm(mv,axis=1).max()*1000),1))
    # shadow under the bone, only in the open-mouth texture
    c=ss(-3,12,d)*np.exp(-np.maximum(d-12,0)/75)*fade*skin_*ss(1300,1180,q[:,2])*(1-.55*cord)+.30*hol+.62*dent; c=np.minimum(c,1); im=bpy.data.images['Lady_Face_Scream_Hair.png']; me=o.data; slot=[i for i,m in enumerate(me.materials) if m.use_nodes and any(n.type=='TEX_IMAGE' and n.image==im for n in m.node_tree.nodes)]
    me.calc_loop_triangles(); lt=[t for t in me.loop_triangles if t.material_index in slot and c[list(t.vertices)].max()>.01]; uv=me.uv_layers.active.data; px_=img.load(TEX+'/Lady_Face_Scream_Hair.png'); h,w=px_.shape[:2]; xy=np.array([[(uv[l].uv[0]*w,(1-uv[l].uv[1])*h) for l in t.loops] for t in lt]); at=np.array([[(c[v],) for v in t.vertices] for t in lt]); M,_=raster(xy,np.arange(len(lt)),at,w,h,grow=1.5); M=blur(M[...,0],3)[...,None]
    img.save(TEX+'/Lady_Face_Scream_Jaw.png',px_*(1-M*np.array([.50,.55,.52]))); im.filepath=TEX+'/Lady_Face_Scream_Jaw.png'; im.reload(); print('shaded triangles',len(lt),'strongest',M.max().round(2))
