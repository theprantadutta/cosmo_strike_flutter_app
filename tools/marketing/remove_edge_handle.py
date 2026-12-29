"""Removes Samsung's see-through side handle from A24 captures: works out its colour and
strength per pixel from a few Home captures, then undoes it. clean(file, out)."""
import glob,sys
import numpy as np
from PIL import Image
X0,X1,Y0,Y1=100,126,470,612
def load(f): return np.asarray(Image.open(f).convert('RGB')).astype(float)
def model(files):
    O=[];B=[]
    for f in files:
        a=load(f); O.append(a[Y0:Y1,X0:X1])
        # what is behind it: same columns, above and below, blended
        h=Y1-Y0; up=a[Y0-h:Y0,X0:X1].mean(0); dn=a[Y1:Y1+h,X0:X1].mean(0)
        w=np.linspace(0,1,h)[:,None,None]; B.append(up*(1-w)+dn*w)
    O=np.stack(O);B=np.stack(B)   # n,h,w,3
    n=O.shape[0]; o=O.transpose(1,2,0,3).reshape(*O.shape[1:3],-1); b=B.transpose(1,2,0,3).reshape(*O.shape[1:3],-1)
    mb=b.mean(-1,keepdims=True);mo=o.mean(-1,keepdims=True)
    k=((b-mb)*(o-mo)).sum(-1)/((b-mb)**2).sum(-1); c=mo[...,0]-k*mb[...,0]
    return k,c
if __name__=='__main__':
    k,c=model(sorted(glob.glob('build/tour_phone/en/home_*.png')))
    print('strength mid',k[60:80,8:18].mean().round(3),'corner',k[0,0].round(3),'offset',c[60:80,8:18].mean().round(1))
    np.savez('build/handle.npz',k=k,c=c)

def clean(f,out=None):
    z=np.load('build/handle.npz'); k,c=z['k'].copy(),z['c'].copy()
    off=np.abs(k-1)<.05; k[off]=1; c[off]=0
    a=load(f); p=a[Y0:Y1,X0:X1]; a[Y0:Y1,X0:X1]=np.clip((p-c[...,None])/k[...,None],0,255)
    Image.fromarray(a.round().astype('uint8')).save(out or f)
