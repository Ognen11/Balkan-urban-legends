"""Dress cloth: plain linen, with the blood lifted from plates 03 and 04. exec'd by stage 5."""
S_=2048; me=ob.data; me.calc_loop_triangles(); tr=np.array([x.vertices[:] for x in me.loop_triangles]); tl=np.array([x.loops[:] for x in me.loop_triangles]); uvv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uvv); uvv=uvv.reshape(-1,2)
D=co(ob); fn=np.cross(D[tr[:,1]]-D[tr[:,0]],D[tr[:,2]]-D[tr[:,0]]); vn=np.zeros_like(D)
for i in range(3): np.add.at(vn,tr[:,i],fn)
vn/=np.maximum(np.linalg.norm(vn,axis=1,keepdims=True),1e-12); outw=np.where((np.abs(D[:,0])<.17)|(D[:,2]<.8),np.sign((vn[:,:2]*(D[:,:2]-[0,-.03])).sum(1)),1); vn*=np.where(outw==0,1,outw)[:,None]
mp,k=raster(uvv[tl]*[S_,-S_]+[0,S_],tr,np.concatenate([D,vn],1)[tr],S_,S_,grow=1.5); X_=mp[...,:3]; N3=mp[...,3:]; lap('dress maps')
exec('\n'.join(l for l in open(HERE+'/skin_body.py').read().split('b3=ref')[0].split('def noise3')[1:2] for l in ['def noise3'+l]))
Yp,Xp=np.mgrid[0:S_,0:S_]; r1=np.random.default_rng(1); th1=blur(r1.normal(0,1,(S_,S_)),1); thr_=np.repeat(np.repeat(r1.normal(0,1,(S_//64,S_)),64,0)[:S_],1,1); thc=np.repeat(r1.normal(0,1,(S_,S_//64)),64,1)[:,:S_]
weave=.5*thr_+.5*thc+.8*th1; a1=noise3(X_,14,1); a2=noise3(X_,60,2); a3=noise3(X_*[1,1,.25],160,3)
b3=img.load(REF+'/03_DancingLady_Body_Front.png'); b4=img.load(REF+'/04_DancingLady_Body_Left_Profile.png'); cl=np.array([.775,.755,.765])
c=cl*(1+.018*a1+.014*a2+.006*a3+.010*weave)[...,None]; dirt=ss(.42,.16,X_[...,2])*np.clip(.45+.5*a1+.4*a2,0,1)*(Yp>S_*.5); c=c*(1-.30*dirt[...,None])+np.array([.45,.38,.33])*.30*dirt[...,None]
# shade under the wrap edge and in the sash creases
fx,fz=X_[...,0],X_[...,2]; e0=np.array([col(572),row(250)]); e1=np.array([col(700),WZ1]); de=(e1-e0)/np.linalg.norm(e1-e0); q1=(fx-e0[0])*de[1]-(fz-e0[1])*de[0]; fm_=ss(0,.4,-N3[...,1])*(fz>WZ1-.002)*(fz<row(250))*(np.abs(fx)<.13)*(Yp<S_*.5); c=c*(1-.34*fm_*np.exp(-np.maximum(-(q1+.005),0)/.007)*(q1<-.005))[...,None]
sb_=(Yp>S_*.5)&(Yp<S_*.52)&(fz>WZ0-.004)&(fz<WZ1+.006); c=c*(1-.09*sb_*(.5+.5*np.cos((fz-WZ0)/(WZ1-WZ0)*6.28*3+1.5*np.sin(np.arctan2(fx,fz*0+X_[...,1]+.03)*2))))[...,None]
def blood(pl,u,v):
    p=bil(pl,u,v); rd=p[...,0]-(p[...,1]+p[...,2])/2; return p,ss(.045,.20,rd)
a=np.zeros((S_,S_)); bc=np.zeros((S_,S_,3))
sx,cz=BODY['spx'],BODY['cz']; u=627+X_[...,0]/sx; v=627-(X_[...,2]-cz)/sx
# her sleeves hang a little closer than in the plate: slide the cuffs over
cuff=(np.abs(X_[...,0])>.135)&(X_[...,2]>.85); u=np.where(cuff,u+np.sign(X_[...,0])*np.interp(v,[300,430,600],[0,10,32]),u)
v=np.where(X_[...,2]<.9,np.minimum(v,1110),v); p,al=blood(b3,u,v); w=ss(-.02,.35,-N3[...,1])*((X_[...,1]<.03)|(X_[...,2]<.95))*(np.abs(X_[...,0])<.19+9*(X_[...,2]<.85)); hair3=(p.mean(2)<.26)&(p[...,0]-p[...,1]<.05); a=al*w; bc=p
u2=627+(X_[...,1])/sx; p2,al2=blood(b4,u2,v); w2=ss(.35,.85,N3[...,0])*(X_[...,0]>0)*(X_[...,2]<1.0); a2_=al2*w2; t2_=(a2_>a); bc=np.where(t2_[...,None],p2,bc); a=np.maximum(a,a2_)
cu=np.zeros((S_,S_)); n9=noise3(X_,48,21); n10=noise3(X_,170,22)
for s_ in'LR':
    d_=(wr[s_]-el[s_])/np.linalg.norm(wr[s_]-el[s_]); e_=(wr[s_]-X_)@d_+.016+.28*(X_[...,2]-wr[s_][2]); i_=(X_[...,0]*(1 if s_=='L' else -1)>.105)&(X_[...,2]>.8)&(X_[...,2]<1.2)&(Yp<S_*.5); k_=1.0 if s_=='R' else .72
    cu=np.maximum(cu,i_*k_*np.clip(ss(.045,.0,e_+.030*n9+.012*n10)*.8+ss(.58,.72,n10*.6+n9*.45)*ss(.12,.02,e_)*.9,0,1))
bc=np.where((cu>a)[...,None],np.array([.42,.10,.11])*(1+.35*n10)[...,None],bc); a=np.maximum(a,cu)
# behind, the big stain runs on from the side seam
back=ss(.1,-.3,-N3[...,1]*-1)*0+ss(.05,-.25,-N3[...,1])*(X_[...,0]<0)*(X_[...,2]<.7)*ss(-.09,-.17,X_[...,0]); q_=al*back; a=np.maximum(a,q_); bc=np.where((back>.5)[...,None],p,bc)
bc=bc*[.86,.72,.72]; c=c*(1-a[...,None])+bc*a[...,None]; c=fill(c,k.astype(float)); img.save(TEX+'/Lady_Dress.png',np.clip(c,0,1))
h=.38*weave+.6*blur(a2,2); gy,gx=np.gradient(blur(h,1)); nr=np.stack([-gx*.9,gy*.9,np.ones_like(gx)],2); nr/=np.linalg.norm(nr,axis=2,keepdims=True); img.save(TEX+'/Lady_Dress_Normal.png',nr*.5+.5)
m_=mat('Lady dress',(.8,.8,.8),.88,.12); nt=m_.node_tree
for n in[n for n in nt.nodes if n.type in('TEX_IMAGE','NORMAL_MAP')]: nt.nodes.remove(n)
for f_,cs in(('Lady_Dress.png','sRGB'),('Lady_Dress_Normal.png','Non-Color')):
    t_=nt.nodes.new('ShaderNodeTexImage'); t_.image=bpy.data.images.load(TEX+'/'+f_,check_existing=True); t_.image.reload(); t_.image.colorspace_settings.name=cs
    if cs=='sRGB': nt.links.new(t_.outputs[0],bsdf(m_).inputs['Base Color'])
    else: q__=nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(t_.outputs[0],q__.inputs[1]); nt.links.new(q__.outputs[0],bsdf(m_).inputs['Normal'])
me.materials.clear(); me.materials.append(m_); lap('dress painted')
