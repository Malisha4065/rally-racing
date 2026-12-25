# Prints where the sun is in a sky image. Usage: blender -b -P blender/find_sun.py -- sky.hdr
import bpy, math, os, sys
import numpy as np
im=bpy.data.images.load(os.path.abspath(sys.argv[-1]))
w,h=im.size; a=np.empty(w*h*4,np.float32); im.pixels.foreach_get(a); a=a.reshape(h,w,4)[:,:,:3]
l=a.sum(2); y,x=np.unravel_index(l.argmax(),l.shape)
print('SUN u=%.4f elev=%.1f max=%.0f'%(x/w,(y/h-0.5)*180,l.max()))
t=l>l.max()*.05; print('SUNCOL',a[t].mean(0)); s=a[h//2:][(l[h//2:]<30)]; print('SKYAVG',s.mean(0),'HORIZ',a[h//2+20:h//2+60].reshape(-1,3).mean(0),'BELOW',a[:h//2-50].reshape(-1,3).mean(0))
