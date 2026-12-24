"""Inks a run of drawings. blender -b --python seq.py -- creature <plate> <part> <parts> | last <part> <parts>"""
import sys,os,glob;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import numpy as np,ink,pages
A=sys.argv[sys.argv.index('--')+1:]
if A[0]=='creature':
    k=A[1];pap=pages.paper(40+list(pages.WORDS).index(k))
    for i,f in enumerate(sorted(glob.glob(f'p4/{k}_*.exr'))):
        if i%int(A[3])!=int(A[2]):continue
        n=int(f[-7:-4])
        b,r,_=ink.draw(f,100+n if n else 3);r=1-(1-r)*min(1,n/7);ink.save(ink.onpaper(b,r,pap),f'tex/art/{k}_{n:03d}.png');print('SEQ',k,n,flush=True)
else:
    J=[(f'last/last_{i:02d}_c.png',f'tex/last/{i:02d}',i) for i in range(28)]+[('last/last_eye_c.png',f'tex/last/eye{i}',28+i) for i in range(4)]
    for j,(f,o,n) in enumerate(J):
        if j%int(A[2])!=int(A[1]):continue
        ink.BLEED=min(1,max(0,(n-3)/9));b,r,_=ink.draw(f,3 if n==0 else 200+n);np.save(o+'.npy',(b*255).astype('u1'));print('SEQ last',n,flush=True)
        if n<12:s=pages.spread(pages.fit(b),pages.fit(r));ink.save(s[:,:pages.W],f'tex/last/left_{n:02d}.png');ink.save(s[:,pages.W:],f'tex/last/right_{n:02d}.png')
