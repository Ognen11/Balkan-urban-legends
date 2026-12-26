"""Contact sheet of a filmed clip: python sheet.py <clip> <columns>"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import img,numpy as np
R=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'renders'); d=f'{R}/anim/{sys.argv[1]}'; f=sorted(os.listdir(d)); n=int(sys.argv[2]); a=[img.load(d+'/'+x) for x in f]; a+=[a[0]*0]*(-len(a)%n); img.save(f'{R}/sheet_{sys.argv[1]}.png',np.concatenate([np.concatenate(a[i:i+n],1) for i in range(0,len(a),n)],0))
