"""Reads GLB files with numpy: used by import_vehicles.py and import_base.py."""
import json,struct,io,re
import numpy as np
from PIL import Image
T={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}; C={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class Model: pass
def load(path, geometry=True):
    """Everything of a GLB in world space: one entry per primitive: name, material, P, N, UV, F."""
    d=open(path,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
    def acc(i):
        a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; c=C[a['type']]; t=np.dtype(T[a['componentType']]); o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0) or t.itemsize*c
        raw=np.frombuffer(b,'u1',count=st*(a['count']-1)+t.itemsize*c,offset=o)
        x=raw.view(t).reshape(-1,c) if st==t.itemsize*c else raw[np.arange(a['count'])[:,None]*st+np.arange(t.itemsize*c)].reshape(-1).view(t).reshape(-1,c)
        return x/np.iinfo(t).max if a.get('normalized') else x
    glob={}; kids=[]
    def walk(i,M,path):
        nd=j['nodes'][i]
        if 'matrix' in nd: m=np.array(nd['matrix'],float).reshape(4,4).T
        else:
            m=np.eye(4); x,y,z,w=nd.get('rotation',[0,0,0,1]); R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]); m[:3,:3]=R*np.array(nd.get('scale',[1,1,1])); m[:3,3]=nd.get('translation',[0,0,0])
        M=M@m; glob[i]=M; path=path+'/'+nd.get('name','')
        if 'mesh' in nd: kids.append((i,path))
        for c in nd.get('children',[]): walk(c,M,path)
    for r in j['scenes'][j.get('scene',0)]['nodes']: walk(r,np.eye(4),'')
    out=[]
    for i,path in kids if geometry else ():
        nd=j['nodes'][i]; M=glob[i]
        for p in j['meshes'][nd['mesh']]['primitives']:
            if p.get('mode',4)!=4: continue
            at=p['attributes']; P=acc(at['POSITION']).astype(float); N=acc(at['NORMAL']).astype(float) if 'NORMAL' in at else None
            F=acc(p['indices']).reshape(-1,3).astype(int) if 'indices' in p else np.arange(len(P)).reshape(-1,3)
            if 'skin' in nd:
                s=j['skins'][nd['skin']]; ib=acc(s['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1); J=np.array([glob[k]@ib[q] for q,k in enumerate(s['joints'])]); ji=acc(at['JOINTS_0']).astype(int); w=acc(at['WEIGHTS_0']); w=w/np.maximum(w.sum(1,keepdims=True),1e-9); A=(J[ji]*w[:,:,None,None]).sum(1)
                P=np.einsum('nij,nj->ni',A[:,:3,:3],P)+A[:,:3,3]; N=np.einsum('nij,nj->ni',A[:,:3,:3],N) if N is not None else None
            else:
                P=P@M[:3,:3].T+M[:3,3]; N=N@np.linalg.inv(M[:3,:3]) if N is not None else None
                if np.linalg.det(M[:3,:3])<0: F=F[:,::-1]
            if N is None:
                N=np.zeros_like(P); f=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]])
                for k in range(3): np.add.at(N,F[:,k],f)
            N=N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-20)
            UV=acc(at['TEXCOORD_0']).astype(float) if 'TEXCOORD_0' in at else np.zeros((len(P),2))
            out.append((path,p.get('material',0),P,N,UV,F))
    def image(tex):
        t=j['textures'][tex['index']]; src=t.get('source',t.get('extensions',{}).get('EXT_texture_webp',{}).get('source')); v=j['bufferViews'][j['images'][src]['bufferView']]; o=v.get('byteOffset',0)
        return Image.open(io.BytesIO(b[o:o+v['byteLength']]))
    return j,out,image
def material(j,m):
    m=j['materials'][m]; p=m.get('pbrMetallicRoughness',{}); s=m.get('extensions',{}).get('KHR_materials_pbrSpecularGlossiness')
    col=p.get('baseColorFactor',[1,1,1,1]); tex=p.get('baseColorTexture'); rough,metal,orm=p.get('roughnessFactor',1.),p.get('metallicFactor',1.),p.get('metallicRoughnessTexture')
    if s: col=s.get('diffuseFactor',[1,1,1,1]); tex=s.get('diffuseTexture'); rough=1-s.get('glossinessFactor',1); metal=0; orm=None
    return dict(name=m.get('name',''),col=col,tex=tex,rough=rough,metal=metal,orm=orm,alpha=m.get('alphaMode','OPAQUE'),emit=m.get('emissiveFactor'),emit_tex=m.get('emissiveTexture'),ext=list(m.get('extensions',{})))
