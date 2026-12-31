"""Builds the lich, an original character, from nothing: his body, joints, clips, and the markers on them that are his events.

    blender -b --factory-startup -P build_lich.py -- [--low] [--pictures FOLDER] [--wgf-home FOLDER]
    python3 build_lich.py --help

It writes lich.glb, his shadow's lich_shadow.glb and lich.blend beside itself, over what is there. README.md has his events."""
import argparse, os, sys
parser=argparse.ArgumentParser(prog='build_lich.py',usage='blender -b --factory-startup -P build_lich.py -- [options]',description=__doc__.split('\n')[0],
    epilog='It writes the .glb files and the .blend beside itself, over what is there: a change made by hand in the .blend is lost.')
parser.add_argument('--low',action='store_true',help="build the 9k version for the game's camera, lich_low and lich_shadow_low, rather than the 25k one")
parser.add_argument('--pictures',metavar='FOLDER',help='also render some of his poses there, as .png')
parser.add_argument('--check',action='store_true',help='also print what percentage of each of his parts is inside the shadow mesh')
parser.add_argument('--wgf-home',metavar='FOLDER',default=os.environ.get('WGF_HOME'),help="the libwgf whose exporter writes the .glb files: an unpacked release, or a checkout's dist/ (default: $WGF_HOME)")
try: import bpy
except ImportError: bpy=None
args=parser.parse_args(sys.argv[1:] if bpy is None else sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])   # Blender's own arguments end at --
if bpy is None: parser.error('it runs in Blender')
if not args.wgf_home: parser.error('name a libwgf with --wgf-home or $WGF_HOME')
if not os.path.isfile(os.path.join(args.wgf_home,'tools','libwgf_export.zip')): parser.error(f'{args.wgf_home} has no tools/libwgf_export.zip')
import bmesh, math, random
from mathutils import Vector as V, Matrix, noise
HERE=os.path.dirname(os.path.abspath(__file__))
LOW=args.low   # fewer, bolder shapes on the same joints
def lo(high,low): return low if LOW else high
random.seed(7); bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; pi=math.pi
def hexc(h):
    c=[int(h[i:i+2],16)/255 for i in (1,3,5)]
    return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]
# name: color, metallic, roughness, edge wear color, emission strength
P=dict(old=lo(('#4a3826',0,.62,'#84694a',0),('#3a2d20',0,.62,'#5c4a36',0)), marrow=('#2b2018',0,.62,'#4e3d2c',0), wrap=('#2a1214',0,.95,'#4a2022',0), collar=lo(('#6e1c1e',0,.95,'#a03a32',0),('#35100f',0,.95,'#5a1c1a',0)), gold=('#8a5c1e',.8,.42,'#e2ad52',0), iron=('#3c3d42',.85,.5,'#8d887e',0), bone=('#b9ac8b',0,.62,'#efe4c2',0), skin=('#6d6264',0,.58,'#a08e88',0), sinew=('#5e211d',0,.42,'#8e3a30',0),
 shroud=('#3a343d',0,.95,'#6d6068',0), blood=('#6e1c1e',0,.95,'#a03a32',0), soul=('#76c814',0,.6,'#76c814',4), stone=('#34353b',0,.9,'#5f5f64',0))
M={}
for k,(c,me,ro,e,em) in P.items():
    m=M[k]=bpy.data.materials.new(k); m.use_nodes=True; m.use_backface_culling=False
    nt=m.node_tree; b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
    b.inputs['Metallic'].default_value=me; b.inputs['Roughness'].default_value=ro
    if em:
        b.inputs['Base Color'].default_value=(.02,.004,.001,1); b.inputs['Emission Color'].default_value=(*hexc(c),1); b.inputs['Emission Strength'].default_value=em
    else:
        a=nt.nodes.new('ShaderNodeVertexColor'); a.layer_name='Col'; nt.links.new(a.outputs['Color'],b.inputs['Base Color'])
HERO=[]; SET=[]; CUR=['root']; TRI=0
def on_(*b): CUR[:]=b
def add(name,verts,faces,mat,rough=0.0,xf=None,group=None,smooth=True):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts],[],faces); 
    if xf is not None: me.transform(xf)
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    if rough:
        bm.normal_update()
        for v in bm.verts: v.co+=v.normal*rough*(noise.noise(v.co*9)+.5*noise.noise(v.co*23))
    bm.normal_update(); c,_,_,e,em=P[mat]; c=V(hexc(c)); e=V(hexc(e)); cols={}
    for v in bm.verts:
        n=[(q.other_vert(v).co-v.co) for q in v.link_edges]
        k=-sum(d.normalized().dot(v.normal) for d in n)/max(1,len(n))
        g=.72+.75*noise.noise(v.co*5+V((3,1,7)))+.55*noise.noise(v.co*17)+.35*noise.noise(v.co*41)
        g*=.55+.45*min(1,max(0,v.co.z/.7)) if mat!='stone' else 1   # grave dirt from below
        if mat=='gold': g=max(.25,g*(.75+1.3*noise.noise(v.co*19+V((2,5,1)))))   # tarnish
        w=max(0,min(1,(k-.10)*3.2))*(.55+.9*max(0,.4+noise.noise(v.co*13)))
        cols[v.index]=(c*max(.22,g)*(1-max(0,min(.7,-k*2.2)))).lerp(e,min(.85,w))
    bm.to_mesh(me); bm.free()
    at=me.color_attributes.new('Col','FLOAT_COLOR','POINT')
    for i in range(len(me.vertices)): at.data[i].color=(*cols[i],1)
    if smooth: me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    me.materials.append(M[mat]); o=bpy.data.objects.new(name,me); S.collection.objects.link(o)
    o['b']=list(CUR); HERO.append(o); return o
def T(loc=(0,0,0),rot=(0,0,0),sc=(1,1,1)):
    from mathutils import Euler
    return Matrix.Translation(loc)@Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()@Matrix.Diagonal((*sc,1))
def grid(nu,nv,f,wrap=False):
    vs=[f(i/nu,j/nv) for j in range(nv+1) for i in range(nu+(0 if wrap else 1))]; w=nu if wrap else nu+1
    return vs,[(j*w+i,j*w+(i+1)%w,(j+1)*w+(i+1)%w,(j+1)*w+i) for j in range(nv) for i in range(nu)]
def resample(p,n):
    L=[0]
    for a,b in zip(p,p[1:]): L.append(L[-1]+math.dist(a,b))
    out=[]
    for i in range(n+1):
        t=L[-1]*i/n; k=min(len(p)-2,max(j for j in range(len(L)) if L[j]<=t+1e-9)); u=(t-L[k])/max(1e-9,L[k+1]-L[k])
        out.append(tuple(a+(b-a)*u for a,b in zip(p[k],p[k+1])))
    return out
def lathe(name,prof,mat,xf=None,seg=40,n=24,wob=None,**k):
    pr=resample(prof,n)
    def f(u,v):
        r,z=pr[round(v*n)]; a=u*2*pi
        if wob: r,z=wob(a,v,r,z)
        return V((r*math.cos(a),r*math.sin(a),z))
    return add(name,*grid(seg,n,f,True),mat,xf=xf,**k)
def rbox(name,size,mat,loc=(0,0,0),rot=(0,0,0),r=.03,n=9,shape=None,**k):
    h=V(size)/2; r=min(r,*h); vs=[]; fs=[]
    for ax in range(3):
        for s in (-1,1):
            def f(u,v):
                p=V((0,0,0)); p[ax]=s*h[ax]; p[(ax+1)%3]=(2*u-1)*h[(ax+1)%3]; p[(ax+2)%3]=(2*v-1)*h[(ax+2)%3]
                q=V([max(-(h[i]-r),min(h[i]-r,p[i])) for i in range(3)]); d=p-q
                p=q+d.normalized()*r if d.length>1e-9 else p
                return shape(p) if shape else p
            a,b=grid(n,n,f); o=len(vs); vs+=a; fs+=[tuple(i+o for i in t) for t in b]
    return add(name,vs,fs,mat,xf=T(loc,rot),**k)
def tube(name,pts,rad,mat,seg=10,n=None,closed=False,xf=None,**k):
    pts=[V(p) for p in pts]; n=n or max(8,len(pts)*3)
    def cr(t):
        m=len(pts) if closed else len(pts)-1; i=min(int(t*m),m-1); u=t*m-i
        g=(lambda j:pts[j%len(pts)]) if closed else (lambda j:pts[max(0,min(len(pts)-1,j))])
        a,b,c,d=g(i-1),g(i),g(i+1),g(i+2)
        return .5*((2*b)+(c-a)*u+(2*a-5*b+4*c-d)*u*u+(3*b-a-3*c+d)*u**3)
    R=(lambda t:rad) if not callable(rad) else rad
    vs=[]; up=None
    for j in range(n+1):
        t=j/n; c=cr(t); d=(cr(min(1,t+.01))-cr(max(0,t-.01))).normalized()
        if up is None: up=d.orthogonal().normalized()
        up=(up-d*up.dot(d)).normalized(); s=d.cross(up)
        vs+=[c+(up*math.cos(2*pi*i/seg)+s*math.sin(2*pi*i/seg))*R(t) for i in range(seg)]
    fs=[(j*seg+i,j*seg+(i+1)%seg,(j+1)*seg+(i+1)%seg,(j+1)*seg+i) for j in range(n) for i in range(seg)]
    if not closed:
        fs+=[tuple(range(seg)),tuple(range(n*seg,(n+1)*seg))]
    return add(name,vs,fs,mat,xf=xf,**k)
def ball(name,r,mat,loc,sc=(1,1,1),seg=24,**k):
    return add(name,*grid(seg,seg//2,lambda u,v:V((r*math.sin(pi*v)*math.cos(2*pi*u),r*math.sin(pi*v)*math.sin(2*pi*u),-r*math.cos(pi*v))),True),mat,xf=T(loc,(0,0,0),sc),**k)
def rivets(pts,r=.013,mat='bronze'):
    for p in pts: ball('rivet',r,mat,p,seg=8)
def chain(a,b,n,r=.018,sag=0,mat='iron'):
    a,b=V(a),V(b); d=(b-a)
    q=d.to_track_quat('X','Z').to_matrix().to_4x4()
    for i in range(n):
        t=(i+.5)/n; c=a+d*t-V((0,0,sag*4*t*(1-t))); L=d.length/n*.72
        ring=[(L*math.cos(x),r*math.sin(x),0) for x in [2*pi*j/8 for j in range(8)]]
        tube('link',ring,r*.33,mat,seg=6,n=16,closed=True,xf=Matrix.Translation(c)@q@Matrix.Rotation(pi/2*(i%2),4,'X'))
def ragged(a,k=1,s=0): return abs(noise.noise(V((math.cos(a)*4*k,math.sin(a)*4*k,s))))+.6*abs(noise.noise(V((math.cos(a)*11*k,math.sin(a)*11*k,s+5))))


import numpy as np, openvdb
# ---- sculpting: signed distances on a grid, blended, then meshed
_L=np.random.RandomState(5).rand(32,32,32).astype(np.float32)
def vn(p):
    i=np.floor(p).astype(int); f=p-i; f=f*f*(3-2*f); r=0
    for a in (0,1):
        for b in (0,1):
            for c in (0,1):
                r=r+_L[(i[...,0]+a)%32,(i[...,1]+b)%32,(i[...,2]+c)%32]*(f[...,0] if a else 1-f[...,0])*(f[...,1] if b else 1-f[...,1])*(f[...,2] if c else 1-f[...,2])
    return r*2-1
def fbm(p,o=4): return sum(vn(p*2.03**k+k*7.1)*.5**k for k in range(o))
def ell(p,c,r): 
    q=(p-np.array(c))/np.array(r); k=np.sqrt((q*q).sum(-1)); q2=q/np.array(r); return k*(k-1)/np.maximum(np.sqrt((q2*q2).sum(-1)),1e-6)
def cap(p,a,b,ra,rb=None):
    rb=ra if rb is None else rb; a=np.array(a,float); b=np.array(b,float); d=b-a; t=np.clip(((p-a)@d)/max(d@d,1e-12),0,1); q=p-a-t[...,None]*d
    return np.sqrt((q*q).sum(-1))-(ra+(rb-ra)*t)
def su(a,b,k): h=np.maximum(k-np.abs(a-b),0)/k; return np.minimum(a,b)-h*h*k*.25
def sd(a,b,k): return -su(-a,b,k)       # a without b
def path(p,pts,r0,r1,d=None,k=.02):
    n=len(pts)-1
    for i in range(n):
        c=cap(p,pts[i],pts[i+1],r0+(r1-r0)*i/n,r0+(r1-r0)*(i+1)/n); d=c if d is None else su(d,c,k)
    return d
def curve(pts,n):
    pts=[np.array(q,float) for q in pts]; m=len(pts)-1; out=[]
    for j in range(n+1):
        t=j/n*m; i=min(int(t),m-1); u=t-i; g=lambda q:pts[max(0,min(m,q))]; a,b,c,d=g(i-1),g(i),g(i+1),g(i+2)
        out.append(.5*((2*b)+(c-a)*u+(2*a-5*b+4*c-d)*u*u+(3*b-a-3*c+d)*u**3))
    return out
def sculpt(name,lo,hi,h,fn,mat,xf=None,rough=.0,freq=9,ao=.06,tint=None,sc=1,copies=()):
    lo=np.array(lo,float); n=np.ceil((np.array(hi)-lo)/h).astype(int)+1
    g=np.stack(np.meshgrid(*[lo[i]+h*np.arange(n[i]) for i in range(3)],indexing='ij'),-1)
    a=np.clip(fn(g),-3*h,3*h).astype(np.float32); G=openvdb.FloatGrid(3*h); G.copyFromArray(a); G.transform=openvdb.createLinearTransform(1.0)
    v,t,q=G.convertToPolygons(0.0,0.0); v=v*h+lo
    f=[tuple(int(i) for i in x[::-1]) for x in q]+[tuple(int(i) for i in x[::-1]) for x in t]
    e=h*.8; N=np.stack([fn(v+np.eye(3)[i]*e)-fn(v-np.eye(3)[i]*e) for i in range(3)],-1); N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)
    occ=np.clip(sum(fn(v+N*ao*s)/(ao*s) for s in (.3,.7,1.3))/3,0,1); edge=np.clip(-fn(v-N*ao*.45)/(ao*.45),0,1)
    ns=fbm(v*freq); fine=fbm(v*freq*4.3); v2=v+N*(rough*(ns+.55*fine))[:,None]
    c=np.array(hexc(P[mat][0])); w=np.array(hexc(P[mat][3])); col=c*np.clip(.8+.55*ns+.45*fine,.2,1.7)[:,None]
    col=col+(w-col)*np.clip((1-edge)*1.3+.25*fine,0,.75)[:,None]
    if tint is not None: col=tint(v,col,ns,fine)
    col=col*(.10+.90*occ**1.5)[:,None]; res=[]
    for X in [xf or Matrix()]+list(copies):
        me=bpy.data.meshes.new(name); me.from_pydata([tuple(x) for x in v2],[],f); me.transform(X); me.polygons.foreach_set('use_smooth',[True]*len(f))
        at=me.color_attributes.new('Col','FLOAT_COLOR','POINT'); at.data.foreach_set('color',np.c_[np.clip(col,0,1),np.ones(len(col))].astype(np.float32).ravel())
        me.materials.append(M[mat]); o=bpy.data.objects.new(name,me); S.collection.objects.link(o); o['b']=list(CUR); HERO.append(o); res.append(o)
        if TRI:
            m=o.modifiers.new('d','DECIMATE'); m.ratio=min(1,TRI/max(1,sum(len(q.vertices)-2 for q in me.polygons)))
            with bpy.context.temp_override(object=o,active_object=o,selected_objects=[o]): bpy.ops.object.modifier_apply(modifier='d')
    return res
# ---- the skull, in its own space: brow to chin about 2 units
SX=((1,),( -1,))
def skull(p,gaunt=1):
    p=p.copy(); x=np.abs(p[...,0]); q=np.stack([x,p[...,1],p[...,2]],-1)
    d=su(ell(p,(0,.12,.48),(.76,.98,.78)),ell(p,(0,.62,.80),(.60,.72,.62)),.3)
    d=su(d,ell(p,(0,-.52,-.12),(.50,.44,.60)),.22); d=su(d,ell(p,(0,-.74,-.55),(.33,.26,.27)),.12)
    d=su(d,cap(q,(.64,-.50,.38),(.10,-.90,.20),.12,.13),.10); d=su(d,cap(q,(.30,-.84,-.30),(.72,-.20,-.10),.11,.075),.08)
    d=su(d,cap(q,(.72,-.20,-.10),(.70,.25,-.02),.075,.09),.08)
    d=sd(d,ell(q,(.33,-.98,.0),(.235,.44,.20)),.07); d=sd(d,ell(q,(.075,-1.05,-.32),(.085,.30,.17)),.04)
    d=sd(d,ell(q,(.96,-.30,.12),(.24,.38,.36)),.10); d=sd(d,ell(q,(.60,-.62,-.62),(.22,.40,.28)),.10); d=sd(d,ell(p,(0,-.35,-.75),(.24,.42,.28)),.06)
    cr=np.abs(p[...,0]-.22-.09*np.sin(p[...,2]*9)-.05*np.sin(p[...,2]*23)); d=np.maximum(d,-np.maximum(cr-.016,.30-p[...,2])+0*d) if gaunt else d
    return d
def jaw(p):
    q=np.stack([np.abs(p[...,0]),p[...,1],p[...,2]],-1)
    return path(q,curve([(.66,.06,-.12),(.60,-.02,-.62),(.50,-.22,-1.10),(.30,-.62,-1.42),(.0,-.80,-1.50)],9),.085,.13,None,.08)
def bonetint(v,c,ns,f):
    s=np.clip(.5+1.6*fbm(v*1.7+3),0,1)[:,None]; return c*(1-.55*s)+np.array(hexc('#2c2016'))*.55*s
def fang(name,pts,r,mat,xf): return tube(name,pts,lambda t:r*(1-t)**.7+.0004,mat,seg=7,n=7,xf=xf)

OUT=HERE+'/'
# ======== joints: name, parent, place at rest
J={}
def jt(n,p,*c): J[n]=(p,V(c))
jt('root',None,0,0,0); jt('pelvis','root',0,.10,1.32); jt('spine_01','pelvis',0,.17,1.58); jt('spine_02','spine_01',0,.24,1.86); jt('chest','spine_02',0,.18,2.12)
jt('neck','chest',0,.04,2.30); jt('head','neck',0,-.18,2.37); jt('jaw','head',0,-.28,2.47)   # the skull sits low, down in the collar
SH,EL={},{}; 
SR,ER_,WR=V((-.40,.04,2.22)),V((-.56,.15,1.74)),V((-.70,-.37,1.72)); SL,EL_,WL=V((.40,.04,2.22)),V((.615,.17,1.71)),V((.74,-.33,1.58))
jt('upperarm_r','chest',*SR); jt('lowerarm_r','upperarm_r',*ER_); jt('hand_r','lowerarm_r',*WR)
jt('upperarm_l','chest',*SL); jt('lowerarm_l','upperarm_l',*EL_); jt('hand_l','lowerarm_l',*WL)
STX,STY=.74,-.47; jt('staff','root',STX,STY,1.58); jt('staff_top','staff',STX,STY,2.86)   # nothing hangs on staff_top: it is where the staff's head is, for the fire it throws
# ======== head, a tenth larger, everything on it half again as thick
HX=T((0,-.30,2.49),(14,0,7),(.168,.168,.168)); on_('head'); TRI=lo(2600,1150)
sculpt('skull',(-1,-1.35,-1.05),(1,1.5,1.6),.05,lambda p:skull(p,0),'bone',HX,.022,2.6,.24,bonetint)
on_('jaw'); TRI=lo(420,180); sculpt('jaw',(-1,-1.2,-1.85),(1,.4,.15),.06,lambda p:jaw(p)-.035,'bone',HX,.018,2.6,.18,bonetint); TRI=0
# a man's teeth, blunt and even, worn by a few centuries: one gone, one chipped
def tooth(a,yo,z0,z1,w,k=1):
    t=V((math.cos(a),math.sin(a),0)); o=V((math.sin(a),-math.cos(a),0)); c=V((.32*math.sin(a),yo-.27*math.cos(a),0)); vs=[]
    R=lo(((0,.80,.050),(.45,1,.062),(.85,.98,.048),(1,.80,.030)),((0,.86,.060),(1,1,.045)))
    for f,ww,dd in R:
        for x,y in ((-1,1),(1,1),(1,-1),(-1,-1)): vs.append(c+t*(x*w*.5*ww)+o*(y*dd)+V((0,0,z0+(z1-z0)*f)))
    n=len(R); add('tooth',vs,[(4*r+q,4*r+(q+1)%4,4*r+4+(q+1)%4,4*r+4+q) for r in range(n-1) for q in range(4)]+[tuple(range(4*n-4,4*n))],'bone',xf=HX)
NT=lo(8,6); TW=2.5*.30/NT*.90
for i in range(NT):
    a=((i+.5)/NT-.5)*2.5; e=abs(a)/1.25
    if i!=lo(5,4): on_('head'); tooth(a,-.68,-.62,-.90+.05*e+(.09 if i==1 else 0)+.012*math.sin(i*5.1),TW)
    on_('jaw'); tooth(a,-.41,-1.42+.08*e,-1.13+.06*e+.014*math.sin(i*3.7+1),TW*.94)
on_('head')
for s in (-1,1): ball('eye',lo(.060,.095),'soul',(0,0,0),seg=lo(8,6)).data.transform(HX@T((.31*s,-.72,-.01)))
for i in range(9):
    a=2*pi*i/9; d=V((math.sin(a),.25-math.cos(a)*.9,.36)).normalized(); L=(1.35,.72,.95,1.25,.66,1.05,1.30,.70,.9)[i]; p=V((0,.18,.62))+V((d.x*.66,d.y*.88,d.z*.70))
    tube('nail',[p-d*.12,p+d*L*.30+V((0,0,.14*L)),p+d*L*.40+V((0,0,.92*L))],lambda t:lo(.150,.185)*(1-t)**.6+.004,lo('iron','bone'),seg=lo(4,3),n=lo(5,3),xf=HX)
# the band: old gold round the feet of the spikes, fitted to the skull
NB=lo(54,18); K=NB//9; CK=lo(1,1.35); O_=V((0,.18,0))
def reach(a,z):   # how far out the bone is, that way, at that height
    u=np.array((math.sin(a),-math.cos(a),0)); t=np.linspace(1.6,.2,281); q=np.array((0,.18,z))+u*t[:,None]; d=skull(q[:,None,None,:],0).ravel(); k=np.nonzero(d<0)[0]; return t[k[0]] if len(k) else .6
rows=[]
for i in range(NB):
    a=2*pi*i/NB; d=V((math.sin(a),.25-math.cos(a)*.9,.36)).normalized(); z=.62+d.z*.70-.06; rows.append((a,z,reach(a,z-.15),reach(a,z+.15)))
sm=lambda k,i:sum(rows[(i+j)%NB][k]*w for j,w in ((-2,.1),(-1,.2),(0,.4),(1,.2),(2,.1)))
vs=[]; HT=(.78,.40,.52,.66,.38,.56,.70,.38,.50)   # a gold point behind every spike, tallest at the brow
for i,(a,z,_,_) in enumerate(rows):
    lo_=max(sm(2,i),sm(3,i)); u=V((math.sin(a),-math.cos(a),0)); f=(i%K)/K; q=i//K; h=CK*max(HT[q]*max(0,1-f*2.1)**1.35,HT[(q+1)%9]*max(0,1-(1-f)*2.1)**1.35)+.02*noise.noise(V((a*3,2,4)))
    if 7.5*K<=i<=8.5*K: h=min(h,.20+.05*(i%3))   # one is broken off
    fl=lambda y:lo_+.07+.30*max(0,y+.1)   # it flares as it rises
    for rr,y in ((lo_-.03,-.20),(fl(-.2)+.06,-.21),(fl(.2)+.05,.2),(fl(.25+h)+.04,.25+h),(fl(.16)-.08,.16)) if LOW else ((lo_-.03,-.17),(fl(-.17)+.03,-.18),(fl(-.10)+.045,-.11),(fl(-.04),-.05),(fl(.13),.12),(fl(.19)+.045,.17),(fl(.25)+.01,.235),(fl(.25+h),.25+h),(fl(.25+h)-.05,.25+h-.01),(fl(.16)-.07,.16)): vs.append(O_+u*rr+V((0,0,z+y)))
RW=lo(10,5); add('band',vs,[(i*RW+j,i*RW+(j+1)%RW,((i+1)%NB)*RW+(j+1)%RW,((i+1)%NB)*RW+j) for i in range(NB) for j in range(RW)],'gold',xf=HX)
a,z,r0,r1=rows[0]; u=V((math.sin(a),-math.cos(a),0)); c=O_+u*(max(sm(2,0),sm(3,0))+.135)+V((0,0,z+.06)); w=V((math.cos(a),math.sin(a),0))
if not LOW: tube('bezel',[c+w*.135*math.cos(2*pi*k/8)+V((0,0,.185*math.sin(2*pi*k/8)))-u*.02 for k in range(8)],.034,'gold',seg=4,n=12,closed=True,xf=HX)
ball('browstone',lo(1,1.35),'soul',(0,0,0),seg=lo(8,6)).data.transform(HX@Matrix.Translation(c)@Matrix.Rotation(a,4,'Z')@Matrix.Diagonal((.115,.075,.165,1)))
on_('head','jaw')
for s in (-1,1): add('cheek',*grid(3,5,lambda u,v:V((s*(.62-.10*u-.05*math.sin(v*pi)),-.10-.42*u,-.16-(1.0+.18*u)*v+.10*u*(1-v)))),'sinew',xf=HX)
# ======== trunk
SP=curve([(0,.10,1.30),(0,.17,1.55),(0,.25,1.85),(0,.20,2.12),(0,.04,2.30),(0,-.14,2.36),(0,-.24,2.45)],12)
CLAV=curve([(.04,-.165,2.178),(.13,-.165,2.190),(.23,-.095,2.225),(.32,-.005,2.280),(.415,.035,2.300)],lo(10,6))
def gribs(p):
    d=path(p,SP,.055,.046,None,.03)
    for c in SP[:5]: d=su(d,ell(p,(0,c[1]-.02,c[2]),(.085,.070,.034)),.012)
    for c in SP[1:]: d=su(d,cap(p,c,(0,c[1]+.12,c[2]-.02),.034,.014),.02)
    for i in range(lo(6,4)):
        t=i/lo(5,3); z=1.87+.34*t; w=.27-.13*abs(t-.4)**1.4; y0=.23-.03*t; dp=.43-.10*t
        for s in (-1,1):
            j=lo((.70,.80,.94,.90,.95,.94),(.74,.92,.94,.94))[i]-(.14 if (i,s)==(lo(3,2),1) else 0)
            d=path(p,[(s*w*math.sin(pi*u*j)**.8 if u>0 else 0,y0-dp*(1-math.cos(pi*u*j))/2,z-.085*math.sin(pi*u*j*.75)) for u in [k/7 for k in range(8)]],lo(.024,.034),lo(.018,.026),d,.014)
    q=np.stack([np.abs(p[...,0]),p[...,1],p[...,2]],-1)
    d=su(d,path(q,CLAV,lo(.019,.024),lo(.019,.024),None,.01),.016); d=su(d,ell(q,(.045,-.165,2.178),(.034,.028,.028)),.02)   # collarbones: thin, S-shaped, a knob at the breastbone
    d=su(d,cap(p,(0,-.19,2.17),(0,-.185,1.95),.036,.020),.025); return su(d,ell(q,(.13,.09,1.36),(.14,.10,.12)),.05)
on_('pelvis','spine_01','spine_02','chest','neck'); TRI=lo(4600,1700)
sculpt('ribcage',(-.52,-.36,1.18),(.52,.44,2.70),.0125,gribs,'bone',rough=.003,freq=12,ao=.06,tint=lambda v,c,n,f:bonetint(v*6,c,n,f))
def meat(p):   # a dark, solid inside, so the gaps between ribs read as depth
    q=np.stack([np.abs(p[...,0]),p[...,1],p[...,2]],-1); d=ell(p,(0,.10,2.03),(.185,.145,.23))
    return su(d,cap(p,(0,.06,2.22),(0,-.18,2.38),.085,.070),.06)
TRI=lo(700,240); sculpt('inside',(-.4,-.4,1.1),(.4,.4,2.7),.022,meat,'sinew',rough=.010,freq=9,ao=.06,tint=lambda v,c,n,f:c*.42)
TRI=lo(700,200)
for s,b in ((-1,'r'),(1,'l')):
    def blade(p):   # the shoulder blade, and its spine hooking over the ball of the arm to meet the collarbone
        q=np.stack([p[...,0]*s,p[...,1],p[...,2]],-1); d=ell(q,(.25,.215,2.10),(.115,.026,.17))
        d=su(d,path(q,curve([(.17,.225,2.20),(.29,.195,2.265),(.39,.125,2.310),(.435,.045,2.312)],6),lo(.018,.022),lo(.026,.030),None,.01),.03); return su(d,cap(q,(.33,.14,2.17),(.365,.09,2.20),.030,.034),.03)
    on_('chest'); sculpt('shoulder',(min(.10*s,.50*s),-.02,1.88),(max(.10*s,.50*s),.28,2.38),.0125,blade,'bone',rough=.003,freq=13,ao=.05,tint=lambda v,c,n,f:bonetint(v*6,c,n,f))
    sh,el=((SR,ER_),(SL,EL_))[s>0]; on_('chest','upperarm_'+b)   # what is left of the muscle: two dry straps
    for y0,y1,k in ((-.005,-.055,.34),(.085,.050,.28)): tube('sinew',[V((.435*s,y0,2.312)),sh+V((.062*s,y1*.9,.015)),sh.lerp(el,k)+V((.030*s,y1*.55,0))],lambda t:lo(.013,.018)*(1.15-.5*t),'sinew',seg=lo(5,3),n=lo(7,3))
on_('spine_02'); ball('heart',.050,'soul',(0,-.075,1.985),(1.1,.7,1.7),seg=lo(10,6))
def arm(sh,el,wr,b):
    def f(p):
        d=su(cap(p,sh,el,.036,.034),ell(p,el,(.062,.062,.062)),.03); d=su(d,ell(p,sh,(.062,.062,.062)),.025); o=np.array((0,.026,.024))
        d=su(d,cap(p,np.array(el)+o,np.array(wr)+o*.6,.031,.027),.016); d=su(d,cap(p,np.array(el)-o,np.array(wr)-o*.6,.027,.031),.016); return su(d,ell(p,wr,(.055,.055,.055)),.03)
    on_('upperarm_'+b,'lowerarm_'+b,'hand_'+b); m=np.array([sh,el,wr]); sculpt('arm',m.min(0)-.1,m.max(0)+.1,.0125,f,'bone',rough=.003,freq=13,ao=.05,tint=lambda v,c,n,f:bonetint(v*6,c,n,f))
    on_('upperarm_'+b,'lowerarm_'+b); tube('sinew',[sh.lerp(el,.12)+V((0,-.045,0)),sh.lerp(el,.5)+V((0,-.06,0)),el+V((0,-.065,.02)),el.lerp(wr,.6)+V((0,-.02,.045))],lambda t:lo(.018,.024),'sinew',seg=lo(5,3),n=lo(9,3))
TRI=lo(900,340); arm(SR,ER_,WR,'r'); arm(SL,EL_,WL,'l'); TRI=0
# the casting hand: 1.4 times the size, claws grown out of the bone
HS=.78   # the size of both hands, 1 is oversized
F={}
for i,(d,k) in enumerate((((-1,-.10,.10),.74),((-.24,-1,.30),1),((.04,-1,.36),1.1),((.31,-1,.30),1.02),((.60,-.90,.16),.84))):
    d=V(d).normalized(); up=V((0,0,1)); a=WR.copy(); b=WR+d*HS*(.095 if i==0 else .145); e=b+(d+up*.45).normalized()*.115*k*HS; f=e+(d+up*1.9 if i else d*.7+V((0,-.75,.55))).normalized()*.145*k*HS
    jt(f'finger_{i}a','hand_r',*b); jt(f'finger_{i}b',f'finger_{i}a',*e); F[i]=(b,e,f)
    on_('hand_r'); LOW or tube('meta',[a,a.lerp(b,.5),b],lambda t:HS*((.024 if i else .031)+.012*abs(2*t-1)**2),'bone',seg=5,n=4)
    on_(f'finger_{i}a'); tube('phal',[b,b.lerp(e,.5),e],lambda t:HS*(lo(.024,.031)+.012*abs(2*t-1)**2),'bone',seg=lo(5,4),n=lo(4,1))
    on_(f'finger_{i}b'); tube('claw',[e,e.lerp(f,.45)+d*.02,f],lambda t:HS*lo(.034,.042)*(1-t)**.75+.002,'bone' if i%2 or LOW else 'iron',seg=lo(5,4),n=lo(5,2))
on_('hand_r')
def palm(p):
    d=ell(p,WR+V((0,-.015,0)),(.050,.050,.038))
    for i,(b,e,f) in F.items(): d=su(d,cap(p,WR,WR.lerp(b,.80),.033,.024),.026)
    return d
TRI=lo(420,150); sculpt('palm',WR+V((-.24,-.28,-.12)),WR+V((.24,.12,.16)),.0115,palm,'bone',rough=.002,freq=13,ao=.04,tint=lambda v,c,n,f:bonetint(v*6,c,n,f)); TRI=0
FIRE=WR+V((.008,-.092,.092)); jt('fire','hand_r',*FIRE); on_('fire'); lathe('handfire',[(.001,-.07),(.05,-.03),(.055,.02),(.030,.10),(.001,.22)],'soul',T(FIRE),seg=lo(7,5),n=lo(6,4))
# ======== the staff and the hand on it
# a real spine: slim, dark with age against his own pale bone, each vertebra with one long process behind and two short ones
NV=28; on_('staff'); st=curve([(STX+.04,STY,.02),(STX-.02,STY,.7),(STX+.01,STY,1.4),(STX-.02,STY,2.1),(STX+.02,STY,2.60)],NV)
def vert(i):
    k=.85+.35*i/NV; a=.6+i*.16; return k,[((math.cos(a+b),math.sin(a+b)),l) for b,l in ((0,.105),(1.9,.066),(-1.9,.066))]
GRIP=(1.42,1.76)
def gstaff(p):
    d=path(p,st[::2],.019,.019,None,.012)
    for i in range(1,NV):
        c=st[i]; k,pr=vert(i)
        if GRIP[0]<c[2]<GRIP[1]: continue
        d=su(d,ell(p,c,(.043*k,.043*k,.026)),.010)
        for (x,y),l in pr: d=su(d,cap(p,c,(c[0]+l*k*x,c[1]+l*k*y,c[2]-.35*l),.016,.006),.010)
    return d
if LOW:
    tube('staff',[V(c) for c in st[::4]]+[V(st[-1])],.022,'marrow',seg=4,n=8)
    for i in range(1,NV):
        c=V(st[i]); k,pr=vert(i)
        if GRIP[0]<c.z<GRIP[1]: continue
        lathe('staff',[(.020,-.032),(.052*k,0),(.020,.032)],'old',T(c,(7*math.sin(i*2.3),7*math.cos(i*1.7),i*40)),seg=5,n=2)
        for (x,y),l in pr[:1]: u=V((x,y,0)); tube('staff',[c+u*.028,c+u*l*1.15*k+V((0,0,-.4*l))],lambda t:.021*(1-t)+.0015,'old',seg=3,n=1)
else:
    TRI=2500; sculpt('staff',(.52,-.70,-.05),(.96,-.24,2.72),.0100,gstaff,'old',rough=.0015,freq=13,ao=.04,tint=lambda v,c,n,f:bonetint(v*5,c,n,f)); TRI=0
# where he holds it, it is bound in dark cloth, which fills his fist
c=V(min(st,key=lambda q:abs(q[2]-1.59))); lathe('wrap',[(.024,GRIP[0]-1.59-.03),(.043,GRIP[0]-1.59),(.047,-.06),(.043,0),(.047,.07),(.043,GRIP[1]-1.59),(.024,GRIP[1]-1.59+.03)],'wrap',T((c.x,c.y,1.59)),seg=lo(10,6),n=lo(12,4))
for i in range(5):
    a=2*pi*i/5+.4; ca,sa=math.cos(a),math.sin(a); H=(.34,.50,.30,.58,.40)[i]
    tube('talon',[(STX+.02+.02*ca,STY+.02*sa,2.54),(STX+.02+.20*ca,STY+.20*sa,2.70),(STX+.02+.20*ca,STY+.20*sa,2.72+H*.45),(STX+.02+.07*ca,STY+.07*sa,2.74+H)],lambda t:lo(.046,.054)*(1-t)**.7+.003,'old',seg=lo(5,4),n=lo(8,5))
ball('staff_soul',.075,'soul',(STX+.02,STY,2.86),(1,1,1.45),seg=lo(10,6))
on_('hand_l')
# the left hand from the outside of the staff: knuckles out, fingers round its front, the thumb round behind and over
KN=[V((STX+.096-.008*i,STY+.010+.005*i,1.652-.048*i)) for i in range(4)]
def lpalm(p):
    d=ell(p,WL,(.042,.048,.048))
    for i,k in enumerate(KN): d=su(d,cap(p,WL+V((.008,0,.022-.015*i)),k,.028,.022),.024)
    return su(d,cap(p,WL+V((-.008,0,.022)),V((STX-.045,STY+.084,1.665)),.028,.023),.024)
TRI=lo(620,170); sculpt('palm',(STX-.16,STY-.10,1.36),(STX+.20,STY+.26,1.82),.0115,lpalm,'bone',rough=.002,freq=13,ao=.04,tint=lambda v,c,n,f:bonetint(v*6,c,n,f)); TRI=0
knob=lambda t:lo(.0185,.023)+.009*abs(2*t-1)**2
for i,k in enumerate(KN):
    L=(1,1.06,1,.88)[i]; a=V((STX+.056*L,STY-.079*L,k.z-.008)); b=V((STX-.047*L,STY-.081*L,k.z-.015)); c=V((STX-.090*L,STY-.003,k.z-.025))
    tube('phal',[k,k.lerp(a,.5)+V((.013,-.006,0)),a],knob,'bone',seg=lo(6,4),n=lo(4,1)); tube('phal',[a,a.lerp(b,.5)+V((0,-.012,0)),b],knob,'bone',seg=lo(6,4),n=lo(4,1))
    tube('claw',[b,b.lerp(c,.55)+V((-.014,-.010,0)),c],lambda t:.026*(1-t)**.75+.002,'iron' if i%2 and not LOW else 'bone',seg=lo(5,4),n=lo(5,2))
a,b,c=V((STX-.045,STY+.084,1.665)),V((STX-.094,STY+.008,1.700)),V((STX-.048,STY-.084,1.722))
tube('phal',[a,a.lerp(b,.5)+V((-.012,.006,0)),b],knob,'bone',seg=lo(6,4),n=lo(4,1)); tube('claw',[b,b.lerp(c,.5)+V((-.016,-.004,0)),c],lambda t:.028*(1-t)**.75+.002,'bone',seg=lo(5,4),n=lo(5,2))
# ======== cloth: ragged by its hem, not by holes, which would sparkle at this size
CH={}   # chains: name -> angle, radii and heights of its two joints
NR,NM=8,7
for i in range(NR):
    a=2*pi*i/NR-pi/2; o=V((math.cos(a),math.sin(a)*.85,0)); p=V((0,.08,0))
    jt(f'robe_{i}a','pelvis',*(p+o*.18+V((0,0,1.36)))); jt(f'robe_{i}b',f'robe_{i}a',*(p+o*.31+V((0,0,.66)))); CH[f'robe_{i}']=o
for i in range(NM):
    a=pi*(-.12+1.24*i/(NM-1)); o=V((math.cos(a),math.sin(a),0)); 
    jt(f'mantle_{i}a','chest',*(V((0,.08,2.14))+V((o.x*.44,o.y*.36,0)))); jt(f'mantle_{i}b',f'mantle_{i}a',*(V((0,.08,1.42))+V((o.x*.54,o.y*.50,0)))); CH[f'mantle_{i}']=o
RB=[f'robe_{i}{k}' for i in range(NR) for k in 'ab']; MB=[f'mantle_{i}{k}' for i in range(NM) for k in 'ab']
def hem(u,k,s): return .16*abs(noise.noise(V((u*k,s,1))))+.13*(abs((u*k*1.7+s)%1-.5)*2)
def grobe(u,v):
    a=-pi/2+.10+u*(2*pi-.20); f=lo(.045*(.15+v)*(math.sin(a*9)+.5*math.sin(a*16+2)),.060*(.15+v)*math.sin(a*7+.4)); r=.165+.34*v**1.35+f; b=max(0,math.sin(a)); z=1.50-(1.50-.02-.9*hem(u,17,3)*.8)*v
    return V((r*math.cos(a),.08+r*.85*math.sin(a)+.24*b*v*v,max(.015,z)))
on_('pelvis',*RB); add('robe',*grid(*lo((66,12),(32,6)),grobe),'shroud',rough=.006)
on_('pelvis','robe_0a','robe_0b'); add('sash',*grid(*lo((6,9),(3,5)),lambda u,v:V(((u-.5)*.25*(1+.3*v),-.135-.27*v**1.3-.012*math.cos(u*6.28),1.52-(1.22-.8*hem(u,5,1))*v))),'blood',rough=.004)
def gmant(u,v):
    a=pi*(-.14+1.28*u); r=.22+.27*math.sin(min(1,v*2)*pi/2)+.10*v+lo(.034*(.3+v)*(math.sin(a*11)+.5*math.sin(a*19+1)),.046*(.3+v)*math.sin(a*9)); d=max(0,v-.2)/.8
    return V((r*math.cos(a)*1.04*(1-.06*d),.06+r*(.66+.32*d)*math.sin(a),2.44-.17*min(1,v/.2)-(1.80-1.25*hem(u,15,7))*d))
on_('chest',*MB); add('mantle',*grid(*lo((60,12),(32,6)),gmant),'shroud',rough=.006)
def gcol(u,v):
    a=pi*(-.02+1.04*u); k=abs((u*9)%1-.5)*2; return V(((.23+.16*v)*math.cos(a),.05+(.23+.24*v)*math.sin(a),2.30+(.30+.20*k)*v*(.6+.45*math.sin(a))))
on_('chest'); add('collar',*grid(*lo((54,5),(18,3)),gcol),'collar',rough=.004)
on_('pelvis'); lathe('girdle',[(.155,1.42),(.195,1.45),(.195,1.54),(.16,1.56)],'iron',T((0,.08,0),(0,0,0),(1,.86,1)),seg=lo(18,9),n=lo(4,3))
def socket(v,c,n,f):   # the low skulls' holes are dark by colour as well as by shape
    c=bonetint(v,c,n,f); x=np.abs(v[:,0]); h=np.minimum(((x-.33)/.27)**2+((v[:,2]-.0)/.25)**2,((x-.05)/.13)**2+((v[:,2]+.33)/.17)**2); return np.where(((h<1)&(v[:,1]<-.25))[:,None],c*.12,c*1.15)
TRI=lo(520,300)
for i,(x,z,r) in enumerate(((-.20,1.20,-14),(.01,1.08,9),(.21,1.22,20))):
    jt(f'trophy_{i}','pelvis',x*.9,-.16,1.46); on_(f'trophy_{i}'); sculpt('trophy',(-1,-1.35,-1.05),(1,1.5,1.6),.085,lambda p:skull(p,0),'bone',T((x,-.27,z),(8,r*.6,r),(lo(.092,.112),)*3),.02,3,.24,lo(bonetint,socket))
    tube('thong',[(x*.9,-.16,1.47),(x,-.26,z+.10)],lambda t:lo(.014,.020),'iron',seg=lo(4,3),n=lo(2,1))
TRI=0
BODY=list(HERO); HERO.clear()
# ======== the shadow mesh: simple, on the same joints, and INSIDE what it stands for: where it stuck out, he shaded himself black
HXI=np.array(HX.inverted())
def shade(p):
    h=p@HXI[:3,:3].T+HXI[:3,3]; d=skull(h,0)*.168+.016; d=su(d,ell(p,(0,-.40,2.34),(.05,.05,.07)),.03)
    d=su(d,path(p,[(0,.04,2.30),(0,-.10,2.35),(0,-.21,2.47)],.050,.050,None,.04),.03); d=np.minimum(d,path(p,[(0,.1,1.3),(0,.2,1.8),(0,.14,2.2),(0,.04,2.30)],.045,.045,None,.04))
    d=su(d,ell(p,(0,.09,2.03),(.20,.155,.23)),.04); d=np.minimum(d,path(np.stack([np.abs(p[...,0]),p[...,1],p[...,2]],-1),CLAV,.016,.016,None,.01))
    for a,b,c in ((SR,ER_,WR),(SL,EL_,WL)): d=su(d,ell(p,a,(.052,.052,.052)),.02); d=su(d,cap(p,a,b,.030,.030),.02); d=su(d,cap(p,b,c,.033,.030),.02)
    for i,(b,e,f) in F.items(): d=su(d,cap(p,WR,b,.030,.026),.01); d=su(d,cap(p,b,e,.026,.024),.01); d=su(d,cap(p,e,f,.024,.016),.01)
    d=su(d,cap(p,st[0],st[-1],.034,.034),.02)
    for i in range(5):
        a=2*pi*i/5+.4; x,y=STX+.02,STY; u,w=math.cos(a),math.sin(a); H=(.34,.50,.30,.58,.40)[i]; d=su(d,path(p,[(x,y,2.56),(x+.19*u,y+.19*w,2.70),(x+.18*u,y+.18*w,2.72+H*.5),(x+.07*u,y+.07*w,2.70+H)],.034,.020,None,.02),.01)
    d=np.minimum(d,ell(p,(STX+.02,STY,2.86),(.06,.06,.09)))
    for i in range(9):
        a=2*pi*i/9+.1; c=V((0,-.22,2.67)); d=np.minimum(d,cap(p,c+V((math.sin(a)*.145,-math.cos(a)*.165,.0)),c+V((math.sin(a)*.18,-math.cos(a)*.20,(.24,.10,.15,.22,.09,.17,.23,.10,.15)[i])),.024,.014))
    z=p[...,2]; r=.13+.29*np.clip((1.45-z)/1.35,0,1); q=np.stack([p[...,0],(p[...,1]-.12)/.95],-1); cone=np.maximum(np.sqrt((q*q).sum(-1))-r,np.maximum(z-1.44,.05-z)); d=np.minimum(d,cone*.9)
    m=np.maximum(np.sqrt((p[...,0]/.47)**2+((p[...,1]-.22)/.33)**2)-1,np.maximum(z-2.16,.80-z)/.4)*.36
    m=np.maximum(m,-ell(p,(0,-.10,1.75),(.40,.48,1.1))); return np.minimum(d,m)   # the cape is hollow
def fatshade(p):
    d=path(p,[(0,.1,1.3),(0,.2,1.8),(0,.12,2.2),(0,-.15,2.45)],.17,.10,None,.1); d=su(d,ell(p,(0,.08,2.0),(.30,.24,.34)),.1); d=su(d,ell(p,(0,-.30,2.66),(.15,.19,.24)),.05); d=su(d,cap(p,(-.4,.05,2.24),(.4,.05,2.24),.10,.10),.06)
    for a,b,c in ((SR,ER_,WR),(SL,EL_,WL)): d=su(d,cap(p,a,b,.062,.055),.03); d=su(d,cap(p,b,c,.055,.05),.03)
    for i,(b,e,f) in F.items(): d=su(d,cap(p,WR,b,.038,.034),.015); d=su(d,cap(p,b,e,.033,.031),.01); d=su(d,cap(p,e,f,.031,.018),.01)
    d=su(d,cap(p,st[0],st[-1],.042,.042),.02); d=su(d,ell(p,(STX+.02,STY,2.88),(.19,.19,.30)),.03)
    for i in range(9):
        a=2*pi*i/9+.1; c=V((0,-.22,2.67)); d=su(d,cap(p,c+V((math.sin(a)*.10,-math.cos(a)*.12,-.02)),c+V((math.sin(a)*.17,-math.cos(a)*.19,(.24,.10,.15,.22,.09,.17,.23,.10,.15)[i])),.030,.014),.01)
    z=p[...,2]; r=.20+.33*np.clip((1.5-z)/1.4,0,1); q=np.stack([p[...,0],(p[...,1]-.12)/.95],-1); cone=np.maximum(np.sqrt((q*q).sum(-1))-r,np.maximum(z-1.5,.05-z)); d=su(d,cone*.9,.05)
    m=np.maximum(np.sqrt((p[...,0]/.50)**2+((p[...,1]-.22)/.36)**2)-1,np.maximum(z-2.25,.75-z)/.4)*.36; return np.minimum(d,m)
def inside(fn):
    r={}
    for o in BODY:
        v=np.array([o.matrix_world@q.co for q in o.data.vertices]); k=o.name.split('.')[0]; a=r.setdefault(k,[0,0]); a[0]+=int((fn(v[:,None,None,:]).ravel()<-.006).sum()); a[1]+=len(v)
    return {k:round(100*a/b) for k,(a,b) in r.items()}
bpy.context.view_layer.update()
if args.check: print('INSIDE fat ',inside(fatshade)); print('INSIDE slim',inside(shade))
CUR[:]=['*']; TRI=lo(3000,1400); sculpt('shadow',(-1.35,-1.05,-.02),(1.05,.85,3.40),.022,shade,'shroud'); TRI=0; SHADOW=list(HERO); HERO.clear()
# ======== the armature and the weights
arm_d=bpy.data.armatures.new('lich'); A=bpy.data.objects.new('lich',arm_d); S.collection.objects.link(A); bpy.context.view_layer.objects.active=A; A.select_set(True); bpy.ops.object.mode_set(mode='EDIT')
KID={n:[k for k,(p,_) in J.items() if p==n] for n in J}; TAIL={}
LAST={'head':V((0,-.30,2.72)),'jaw':V((0,-.46,2.29)),'staff':V((STX,STY,2.7)),'staff_top':V((STX,STY,3.0)),'hand_r':WR+V((0,-.16,.05)),'hand_l':WL+V((0,-.14,0)),'fire':FIRE+V((0,0,.1)),'pelvis':J['spine_01'][1],'chest':J['neck'][1],'root':V((0,0,.2))}
for n,(p,c) in J.items():
    t=LAST.get(n)
    if t is None and n.startswith('finger') and n.endswith('b'): t=F[int(n[7])][2]
    if t is None and n[:-1]+'b' in J and n.endswith('a'): t=J[n[:-1]+'b'][1]
    if t is None and n.startswith('robe'): t=c+CH[n[:-1]]*.12-V((0,0,.6))
    if t is None and n.startswith('mantle'): t=c+CH[n[:-1]]*.05-V((0,0,.65))
    if t is None and n.startswith('trophy'): t=c-V((0,.08,.3))
    if t is None: t=J[KID[n][0]][1]
    TAIL[n]=t; e=arm_d.edit_bones.new(n); e.head=c; e.tail=t
    if p: e.parent=arm_d.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT')
NAMES=list(J); HEADS=np.array([J[n][1] for n in NAMES]); TAILS=np.array([TAIL[n] for n in NAMES])
def weigh(o,power=5):
    v=np.array([o.matrix_world@x.co for x in o.data.vertices]); b=list(o['b'])
    if b==['*']:   # the shadow: the nearest of the joints that hold its shapes
        b=[n for n in NAMES if n not in('root','jaw','fire','staff_top') and not n.startswith('trophy')]
    ix=[NAMES.index(n) for n in b]; D=[]
    for i in ix:
        h,t=HEADS[i],TAILS[i]; d=t-h; u=np.clip(((v-h)@d)/(d@d),0,1); D.append(np.linalg.norm(v-h-u[:,None]*d,axis=1))
    W=1/np.maximum(np.array(D).T,.004)**power
    if len(b)>4: 
        cut=-np.sort(-W,axis=1)[:,3:4]; W=np.where(W>=cut,W,0)
    W/=W.sum(1,keepdims=True); W[W<.04]=0; W/=W.sum(1,keepdims=True)
    for k,n in enumerate(b):
        g=o.vertex_groups.new(name=n)
        for w in np.unique(np.round(W[:,k],3)):
            if w>0: g.add([int(i) for i in np.nonzero(np.round(W[:,k],3)==w)[0]],float(w),'REPLACE')
one=M['bone']; one.name='lich'; b1=next(n for n in one.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); b1.inputs['Roughness'].default_value=.68
def fuse(parts,name):
    bpy.context.view_layer.update()
    for o in parts:
        if LOW and name=='lich_body' and not o.name.startswith(('robe','mantle','sash','shoulder','inside','arm','phal','palm')) and o.data.materials[0].name!='soul': o.data.set_sharp_from_angle(angle=math.radians(34))
        o.data.transform(o.matrix_world); o.matrix_world=Matrix(); weigh(o,4 if o.name.startswith(('robe','mantle','sash')) else 6)
        if o.data.materials[0].name!='soul': o.data.materials[0]=one
    with bpy.context.temp_override(active_object=parts[0],selected_editable_objects=parts,selected_objects=parts): bpy.ops.object.join()
    o=parts[0]; o.name=name; o.data.name=name; o.parent=A; m=o.modifiers.new('a','ARMATURE'); m.object=A; return o
def ntri(o): return sum(len(p.vertices)-2 for p in o.data.polygons)
from collections import Counter
cnt=Counter()
for o in BODY: cnt[o.name.split('.')[0]]+=ntri(o)
print('PARTS',dict(cnt)); body=fuse(BODY,'lich_body'); shad=fuse(SHADOW,'lich_shadow'); print('GAME TRIS',ntri(body),'SHADOW',ntri(shad),'JOINTS',len(J))
# ======== the clips: a pose is a turn about each joint, in the world's axes at rest, then keyed
from mathutils import Quaternion as Q
ORDER=NAMES; RESTM={n:A.data.bones[n].matrix_local.copy() for n in J}
def about(c,q): return Matrix.Translation(c)@q.to_matrix().to_4x4()@Matrix.Translation(-c)
JAW=.75   # + opens it; it already hangs a little open at rest
def eu(x=0,y=0,z=0): return Q((0,0,1),math.radians(z))@Q((0,1,0),math.radians(y))@Q((1,0,0),math.radians(x))
def frame3(a,b):  # axes from a direction and a side
    x=a.normalized(); z=x.cross(b).normalized(); return Matrix((x,z.cross(x),z)).transposed()
def ik(D,s,e,w,target,pole):
    S0=D@s; l1=(e-s).length; l2=(w-e).length; d=target-S0; L=min(d.length,(l1+l2)*.995); d=d.normalized(); c=(l1*l1+L*L-l2*l2)/(2*l1*L); c=max(-1,min(1,c))
    side=(pole-d*pole.dot(d)).normalized(); E=S0+d*l1*c+side*l1*math.sqrt(1-c*c); Wn=S0+d*L; rs=(e-s.lerp(w,.5))
    up=(frame3(E-S0,side)@frame3(e-s,rs).transposed()).to_4x4(); lo=(frame3(Wn-E,side)@frame3(w-e,rs).transposed()).to_4x4()
    return Matrix.Translation(S0)@up@Matrix.Translation(-s), Matrix.Translation(E)@lo@Matrix.Translation(-e), Wn
def ss(x): x=max(0,min(1,x)); return x*x*(3-2*x)
def keyed(keys,t):
    for (t0,a),(t1,b) in zip(keys,keys[1:]):
        if t<=t1: k=ss((t-t0)/(t1-t0)); return [x+(y-x)*k for x,y in zip(a,b)]
    return list(keys[-1][1])
#        lift lean twist headx jaw  hand x,y,z            hand pitch  curl  staff z, tilt back, out  fire
TRAY=Q((0,0,1),math.radians(-115))   # palm up beside the shoulder, fingers out: a shot-putter's hand
PALM=Matrix(((-1,0,0),(0,0,-1),(0,-1,0))).to_quaternion()   # palm to the front, fingers up
def turn(h):
    a,b=ss(min(1,h/1.2)),ss(max(0,min(1,(h-.8)/1.2))); q=Q().slerp(TRAY,a); p=PALM if q.dot(PALM)>=0 else -PALM
    return q.slerp(p,b)
REST=[0,0,0,0,0, 0,0,0, 0, 0, 0,0,0, 1]
TS=30/30   # the strike: three frames from the wind-up to a straight arm
CAST=[(0,REST),(.60,[.08,-20,-42,-14,6, -.12,1.20,.92, 1.3,-14, .40,11,6, 1.4]),(27/30,[.12,-25,-54,-18,12, -.10,1.50,1.12, 1.78,-16, .50,15,8, 1.7]),(TS,[-.12,27,32,2,32, .18,-.70,.38, 2,20, 0,-5,0, 1.7]),(1.13,[-.15,31,37,0,34, .19,-.75,.36, 2,24, 0,-6,0, 1]),(1.33,[-.09,22,26,2,24, .16,-.60,.34, 2,14, 0,-4,0, 1]),(1.62,[-.08,19,22,2,18, .15,-.55,.32, 2,10, 0,-3,0, 1]),(2.4,REST)]
# the rest of what he does, in the same columns
MOVE=[.10,13,0,-9,4, -.02,.10,.06, 0,0, .13,-11,0, .85]   # he glides, leaning into it, the staff off the floor
HIT=1.17; SLAM=[(0,REST),(.16,[-.08,9,-6,6,4, .02,.04,-.08, 0,8, 0,-2,0, 1]),(.62,[.34,-17,18,-16,16, -.20,.06,.52, 0,-14, 1.42,13,2, 1.3]),(1.04,[.40,-22,21,-19,22, -.22,.10,.62, 0,-16, 1.56,17,2, 1.4]),(HIT,[-.20,28,-12,-6,36, -.22,.26,.02, 0,14, 0,-4,0, 1]),(1.26,[-.25,33,-14,-4,38, -.22,.28,-.04, 0,16, 0,-5,0, 1]),(1.62,[-.19,26,-10,0,26, -.18,.20,-.02, 0,10, 0,-4,0, 1]),(2.45,REST)]
RISE=1.35; SUMMON=[(0,REST),(.42,[-.10,15,5,17,4, .05,.05,-.18, 0,20, 0,-3,0, .7]),(RISE,[.36,-18,-5,-42,34, -.10,-.02,1.48, 0,-14, 1.52,3,7, 2.2]),(2.4,[.46,-21,-3,-50,42, -.14,.02,1.60, 0,-20, 1.66,4,9, 2.6]),(3.55,[.50,-23,-6,-53,46, -.16,.04,1.66, 0,-24, 1.72,5,10, 2.8]),(3.82,[.10,8,-3,6,24, -.06,-.10,.36, 0,14, 0,-2,1, 1.3]),(4.7,REST)]
# with both hands on the staff, like a spear. Set about his own front, before the twist: where his right hand holds it (x, y, z), which way its
# head points (to his left, up), how far up the staff the right and the left hand are, how far he lunges, and how much of this there is
COMBO=[(0,REST),(.40,[.06,-6,46,-6,8, 0,0,0, 0,0, 0,0,0, .001]),(.52,[.08,-8,52,-8,12, 0,0,0, 0,0, 0,0,0, .001]),(.72,[-.10,16,-44,2,28, 0,0,0, 0,0, 0,0,0, .001]),(.92,[-.10,15,-54,2,22, 0,0,0, 0,0, 0,0,0, .001]),(1.02,[-.06,10,-56,0,14, 0,0,0, 0,0, 0,0,0, .001]),(1.22,[-.08,15,44,0,28, 0,0,0, 0,0, 0,0,0, .001]),(1.40,[.02,6,56,-4,18, 0,0,0, 0,0, 0,0,0, .001]),(1.78,[.34,-17,4,-14,18, 0,0,0, 0,0, 0,0,0, .001]),(2.02,[.38,-20,2,-16,24, 0,0,0, 0,0, 0,0,0, .001]),(2.17,[-.22,31,-4,2,42, 0,0,0, 0,0, 0,0,0, .001]),(2.5,[-.22,30,-4,2,32, 0,0,0, 0,0, 0,0,0, .001]),(2.86,[-.04,-5,-40,-6,12, 0,0,0, 0,0, 0,0,0, .001]),(2.96,[-.03,-7,-42,-6,14, 0,0,0, 0,0, 0,0,0, .001]),(3.1,[-.14,24,12,-2,38, 0,0,0, 0,0, 0,0,0, .001]),(3.36,[-.15,25,13,-2,34, 0,0,0, 0,0, 0,0,0, .001]),(3.75,[-.04,8,-6,0,8, 0,0,0, 0,0, 0,0,0, .001]),(4.4,REST)]
THRUST=[(0,REST),(.40,[-.06,2,-34,-4,6, 0,0,0, 0,0, 0,0,0, .001]),(.72,[-.04,-6,-42,-6,12, 0,0,0, 0,0, 0,0,0, .001]),(.86,[-.14,24,12,-2,38, 0,0,0, 0,0, 0,0,0, .001]),(1.10,[-.15,25,13,-2,34, 0,0,0, 0,0, 0,0,0, .001]),(1.45,[-.04,8,-6,0,8, 0,0,0, 0,0, 0,0,0, .001]),(2.0,REST)]
SPEAR=dict(combo=[(0,[-.05,-.46,1.66, 70,60, .75,1.40, 0, 0]),(.22,[-.05,-.46,1.66, 80,45, .60,1.20, 0, 1]),(.40,[-.06,-.46,1.72, 98,24, .34,.80, 0, 1]),(.52,[-.06,-.44,1.74, 106,27, .34,.80, 0, 1]),(.72,[.20,-.52,1.66, -36,-10, .34,.72, .25, 1]),(.92,[.20,-.50,1.64, -46,-8, .34,.72, .25, 1]),(1.02,[.18,-.48,1.66, -48,4, .34,.72, .22, 1]),
  (1.22,[-.04,-.54,1.62, 72,-6, .34,.76, .38, 1]),(1.40,[-.06,-.48,1.68, 92,8, .34,.78, .32, 1]),(1.78,[-.02,-.64,2.66, 0,112, .34,.76, .05, 1]),(2.02,[-.02,-.62,2.70, 0,121, .34,.76, 0, 1]),(2.17,[-.04,-.76,1.52, 0,-24, .34,.76, .42, 1]),(2.50,[-.04,-.74,1.52, 0,-24, .34,.76, .42, 1]),(2.86,[-.46,.22,1.62, 40,2, .40,1.26, -.12, 1]),(2.96,[-.46,.24,1.62, 42,2, .40,1.26, -.16, 1]),(3.10,[-.04,-.66,1.70, -12,-3, .40,.74, .80, 1]),(3.36,[-.04,-.67,1.69, -13,-3, .40,.74, .84, 1]),(3.75,[-.20,-.35,1.62, 30,30, .55,1.20, .30, 1]),(4.12,[-.10,-.40,1.60, 60,65, .70,1.35, 0, 0]),(4.4,[-.10,-.40,1.60, 60,65, .70,1.35, 0, 0])],
 thrust=[(0,[-.10,-.40,1.60, 60,60, .70,1.35, 0, 0]),(.22,[-.20,-.25,1.58, 50,40, .55,1.30, 0, 1]),(.40,[-.42,.10,1.60, 38,4, .40,1.22, -.06, 1]),(.72,[-.46,.24,1.62, 42,2, .40,1.26, -.16, 1]),(.86,[-.04,-.66,1.70, -12,-3, .40,.74, .80, 1]),(1.10,[-.04,-.67,1.69, -13,-3, .40,.74, .84, 1]),(1.45,[-.20,-.35,1.62, 30,30, .55,1.20, .30, 1]),(1.80,[-.10,-.40,1.60, 60,65, .70,1.35, 0, 0]),(2.0,[-.10,-.40,1.60, 60,65, .70,1.35, 0, 0])])
HURT=[(0,REST),(.08,[-.05,-17,15,-17,20, .10,.16,.12, 0,14, .03,6,3, .55]),(.17,[-.06,-14,13,-8,16, .09,.14,.08, 0,12, .02,5,2, .7]),(.55,REST)]
GONE=3.35; DEATH=[(0,REST),(.10,[-.05,-18,-18,-16,24, .10,.18,.10, 0,14, .02,5,3, .5]),(.50,[-.20,32,-10,14,12, .20,.10,-.30, 0,10, 0,-6,-2, .25]),(1.05,[-.24,37,-6,20,6, .22,.05,-.38, 0,8, 0,-7,-2, .15]),(1.35,[-.18,28,-2,-8,24, .20,.05,-.30, 0,14, 0,-5,-1, .4]),(1.70,[-.23,35,-6,12,10, .22,.05,-.36, 0,8, 0,-7,-2, .2]),(2.35,[.55,-20,4,-44,46, -.30,.10,1.55, 0,-20, 1.50,6,12, 1.8]),(3.30,[.95,-27,6,-56,54, -.36,.14,1.88, 0,-28, 1.95,8,14, 3.0]),(GONE,[.95,-27,6,-56,54, -.36,.14,1.88, 0,-28, 1.95,8,14, .001]),(6.0,[.95,-27,6,-56,54, -.36,.14,1.88, 0,-28, 1.95,8,14, .001])]
KEYS=dict(combo=COMBO,thrust=THRUST,cast=CAST,slam=SLAM,summon=SUMMON,hurt=HURT,death=DEATH); LOOP=('idle','move')
REL=[None]
LIVE={}
def dead(t,cloth):   # what held him together is gone: his clothes drop empty, the staff topples, the skull bounces and rolls
    if not LIVE: LIVE.update(pose('death',GONE,6.0,cloth,True))
    D=dict(LIVE); L=LIVE; ta=t-GONE; u=min(1,(ta/.66)**2); st2=lambda a,b:a+(b-a)*u
    def go(n,rest,to,q):   # its joint falls to a place and a turn
        a=L[n]@V(rest); z=a.lerp(V(to),u); R=L[n].to_quaternion().slerp(q,u); return Matrix.Translation(z)@R.to_matrix().to_4x4()@Matrix.Translation(-V(rest))
    pc=J['pelvis'][1]; cc=J['chest'][1]; PT=V((0,.12,.42)); CT=V((.03,-.12,.66)); QP,QC=eu(8,-4,5),eu(58,8,14)
    D['pelvis']=go('pelvis',pc,PT,QP); D['chest']=go('chest',cc,CT,QC)
    for n,k in (('spine_01',.35),('spine_02',.70)): D[n]=go(n,J[n][1],PT.lerp(CT,k)+V((0,.03,0)),QP.slerp(QC,k))
    D['neck']=D['chest']@(L['chest'].inverted()@L['neck'])@about(J['neck'][1],eu(26*u))
    # the skull
    c=V((0,-.30,2.55)); a=L['head']@c; z0,zf,g=a.z,.20,9.8; tf=math.sqrt(2*(z0-zf)/g); x=ta-tf; z=z0-.5*g*ta*ta if x<0 else zf
    for h in (.24,.06):
        d=2*math.sqrt(2*h/g)
        if 0<=x<d: z=zf+x*(d-x)*g/2
        x-=d
        if x<0: break
    e=1-(1-min(1,ta/1.75))**2; xy=a.lerp(V((-.42,-1.30,0)),e); q=eu(-360*(1-e)+6*e,64*e,24*e)@L['head'].to_quaternion().slerp(Q(),e)
    D['head']=Matrix.Translation((xy.x,xy.y,z))@q.to_matrix().to_4x4()@Matrix.Translation(-c); D['jaw']=D['head']@about(J['jaw'][1],eu(JAW*(40-22*e)-3.7,0,0))
    # the staff goes over to his left
    b=V((STX,STY,0)); a=L['staff']@b; k=ta/.95; th=86*min(1,k**2.4)-(4.5*math.sin(pi*(k-1)/.32) if 1<k<1.32 else 0); v=min(1,ta/.4)
    D['staff']=Matrix.Translation(a.lerp(V((STX+.04,STY,.075)),v))@(Q(V((.35,.92,0)).normalized(),math.radians(th))@L['staff'].to_quaternion().slerp(Q(),v)).to_matrix().to_4x4()@Matrix.Translation(-b)
    # the arms, down on the floor from wherever the shoulders are
    for sd,s_,e_,w_,o1,o2 in (('r',SR,ER_,WR,V((-.9,-.45,0)),V((-.55,-.85,0))),('l',SL,EL_,WL,V((.95,-.1,0)),V((.6,-.8,0)))):
        p=D['chest']@s_
        for n,h,tl,o in ((f'upperarm_{sd}',s_,e_,o1),(f'lowerarm_{sd}',e_,w_,o2)):
            r0=tl-h; l=r0.length; dz=max(-.97*l,.07-p.z); w=o.normalized()*math.sqrt(max(0,l*l-dz*dz))+V((0,0,dz)); q=L[n].to_quaternion(); q=(q@r0).rotation_difference(w)@q; R=L[n].to_quaternion().slerp(q,u)
            D[n]=Matrix.Translation(p)@R.to_matrix().to_4x4()@Matrix.Translation(-h); p=D[n]@tl
        hd=f'hand_{sd}'; lo_=f'lowerarm_{sd}'; D[hd]=D[lo_]@L[lo_].inverted()@L[hd]
    for n in J:
        if n.startswith('finger') or n=='fire': D[n]=D['hand_r']@L['hand_r'].inverted()@L[n]
    for i in range(3): n=f'trophy_{i}'; D[n]=D['pelvis']@about(J[n][1],eu(-2-64*u,0,(i-1)*14*u))
    # cloth folds up on the floor as what it hangs from comes down
    for i,(n,o) in enumerate(CH.items()):
        ax=V((-o.y,o.x,0)).normalized(); a1,a2=cloth[n]; pa=J[n+'a'][0]; out=n[0]=='m' or i in (3,5)
        for k,nx in (('a','b'),('b',None)):
            h=J[n+k][1]; tl=J[n+nx][1] if nx else TAIL[n+k]; l=(tl-h).length*(1 if nx else 1.05); p=D[pa]@h; fl=.10+.03*(i%3) if nx else .03
            th=math.degrees(math.acos(max(-1,min(1,(p.z-fl)/l)))); th=th if (nx or out) else -th
            q0=L[J[n+'a'][0]].to_quaternion()@Q(ax,-math.radians(a1 if nx else a2+a1)); q=Q(ax,-math.radians(th)); w=ss(min(1,ta/.40)); R=q0.slerp(q,w)
            D[n+k]=Matrix.Translation(p)@R.to_matrix().to_4x4()@Matrix.Translation(-h); pa=n+k
    return D
GRIP=V((0,-.105,.050)); MISS={}
def axes(d,a): a=(a-d*a.dot(d)).normalized(); return Matrix((d,a,d.cross(a))).transposed()
def mix(A_,B_,w): return Matrix.Translation(A_.translation.lerp(B_.translation,w))@A_.to_quaternion().slerp(B_.to_quaternion(),w).to_matrix().to_4x4()
def held(D,clip,t,tw):   # both hands on the staff
    x,y,z,az,el,ur,ul,fwd,w=keyed(SPEAR[clip],t)
    if w<=0: return 0
    Z=eu(0,0,tw); az,el=math.radians(az),math.radians(el); d=Z@V((math.sin(az)*math.cos(el),-math.cos(az)*math.cos(el),math.sin(el))); P=Z@V((x,y,z))+V((0,-fwd,D['pelvis'].translation.z*.6)); Lp=P+d*(ul-ur)
    q=axes(d,Lp-D['chest']@SL)@axes(V((0,0,1)),V((.34,-.37,0))).transposed(); st=Matrix.Translation(P)@q.to_4x4()@Matrix.Translation(-V((STX,STY,ur))); D['staff']=mix(D['staff'],st,w)
    hl=D['staff']@Matrix.Translation((0,0,(ul-WL.z)*w)); D['upperarm_l'],D['lowerarm_l'],Wn=ik(D['chest'],SL,EL_,WL,hl@WL,V((.45,.5,-.75))); e1=(Wn-hl@WL).length; D['hand_l']=Matrix.Translation(Wn)@hl.to_3x3().to_4x4()@Matrix.Translation(-WL)
    s=D['staff'].to_3x3()@V((0,0,1)); G=D['staff']@V((STX,STY,ur)); qr=axes(s,G-D['chest']@SR)@axes(V((-1,0,0)),V((0,-1,0))).transposed()   # thumb to the staff's head, fingers away from him
    hr=mix(D['hand_r'],Matrix.Translation(G)@qr.to_4x4()@Matrix.Translation(-(WR+GRIP)),w); D['upperarm_r'],D['lowerarm_r'],Wn=ik(D['chest'],SR,ER_,WR,hr@WR,V((-.55,.45,-.70))); e2=(Wn-hr@WR).length; D['hand_r']=Matrix.Translation(Wn)@hr.to_3x3().to_4x4()@Matrix.Translation(-WR)
    m=MISS.setdefault(clip,[]); m.append((round(t,2),round(e1,2),round(e2,2))); return w
def pose(clip,t,T_,cloth,live=False):
    if clip=='death' and t>GONE and not live: return dead(t,cloth)
    w=2*pi/T_ if clip in LOOP else 0; p=keyed(KEYS[clip],t) if clip in KEYS else list(MOVE if clip=='move' else REST); si=lambda k,f=0:math.sin(w*k*t+f)
    if clip in KEYS: si=lambda k,f=0:math.sin(f)
    lift,lean,tw,hx,jaw,hxx,hyy,hzz,hp,curl,sz,sb,so,fi=p; D={}
    if clip=='summon': k=ss((t-1.0)/.4)*(1-ss((t-3.5)/.2)); hxx+=.012*k*math.sin(t*61); hzz+=.012*k*math.sin(t*47); hx+=1.5*k*math.sin(t*53); lift+=.008*k*math.sin(t*43)   # it shakes him
    if clip=='death': k=ss((t-1.8)/1.4); hxx+=.02*k*math.sin(t*61); hzz+=.02*k*math.sin(t*47); hx+=3*k*math.sin(t*53); tw+=3*k*math.sin(t*39); lift+=.012*k*math.sin(t*43)
    D['root']=Matrix.Translation((0,0,0)); D['pelvis']=D['root']@Matrix.Translation((.012*si(1),-.012*lean-(keyed(SPEAR[clip],t)[7] if clip in SPEAR else 0),lift+.022*si(1,1)))@about(J['pelvis'][1],eu(lean*.25,1.2*si(1),tw*.2))
    for n,k in (('spine_01',.25),('spine_02',.25),('chest',.25)): D[n]=D[J[n][0]]@about(J[n][1],eu(lean*k+1.1*si(1,2),.8*si(1,.6),tw*.27))
    D['neck']=D['chest']@about(J['neck'][1],eu(hx*.4+1.5*si(1,2.6),0,-tw*.35+2.5*si(1,.3))); D['head']=D['neck']@about(J['head'][1],eu(hx*.6-lean*.45+2*si(1,3.4),3*si(1,1.2),-tw*.35+4*si(1,.1)))
    D['jaw']=D['head']@about(J['jaw'][1],eu(JAW*jaw-2.5-2.5*si(2,.5),0,0))
    # the staff stands on the floor by itself; the left hand goes where it is
    D['staff']=Matrix.Translation((0,0,sz))@about(V((STX,STY,0)),eu(-sb+.5*si(1,1),so+.5*si(1),0)); wl=D['staff']@WL
    D['upperarm_l'],D['lowerarm_l'],Wn=ik(D['chest'],SL,EL_,WL,wl,V((.25,.7,-.75))); D['hand_l']=Matrix.Translation(Wn)@D['staff'].to_3x3().to_4x4()@Matrix.Translation(-WL)
    tr=WR+V((hxx+.015*si(1,.4),hyy+.012*si(1,2),hzz+.03*si(1,1.4))); D['upperarm_r'],D['lowerarm_r'],Wn=ik(D['chest'],SR,ER_,WR,tr,V((-.38,.65,-.75))); D['hand_r']=Matrix.Translation(Wn)@(turn(hp)@eu(3*si(1,2.2),4*si(1,.9),0)).to_matrix().to_4x4()@Matrix.Translation(-WR)
    grip=held(D,clip,t,tw) if clip in SPEAR else 0
    for i in range(5):
        c=(curl+5*si(1,i*.7)+4*si(2,i*1.3))*(1-grip)-(78 if i else 40)*grip; ax=V((1,0,0)) if i else V((.4,-.9,0)).normalized()
        D[f'finger_{i}a']=D['hand_r']@about(J[f'finger_{i}a'][1],Q(ax,math.radians(c*.6))); D[f'finger_{i}b']=D[f'finger_{i}a']@about(J[f'finger_{i}b'][1],Q(ax,math.radians(c)))
    f=fi*(1+.10*si(3)+.06*si(5,1)); base=FIRE-V((0,0,.07)); go=t-TS if clip=='cast' else -1
    if go<0: D['fire']=D['hand_r']@Matrix.Translation(base)@Matrix.Diagonal((f,f,f*(1+.1*si(4,2)),1))@Matrix.Translation(-base)
    elif go<.42:   # it flies, stretched, straight ahead
        if REL[0] is None: REL[0]=D['hand_r'].copy()
        k=1.5 if go<.34 else .001; D['fire']=Matrix.Translation((0,-17*go,-1.2*go))@REL[0]@Matrix.Translation(base)@Matrix.Diagonal((k,k,k*1.5,1))@Matrix.Translation(-base)
    else:          # and a new one grows in the palm
        k=max(.001,ss((t-1.85)/.45)); D['fire']=D['hand_r']@Matrix.Translation(base)@Matrix.Diagonal((k,k,k,1))@Matrix.Translation(-base)
    for n,o in CH.items():
        a1,a2=cloth[n]; ax=V((-o.y,o.x,0)).normalized()   # outward is about the tangent
        D[n+'a']=D[J[n+'a'][0]]@about(J[n+'a'][1],Q(ax,-math.radians(a1))); D[n+'b']=D[n+'a']@about(J[n+'b'][1],Q(ax,-math.radians(a2)))
    for i in range(3): D[f'trophy_{i}']=D['pelvis']@about(J[f'trophy_{i}'][1],eu(-2-2.5*si(1,i)-max(0,-lean)*.5,3*si(1,i*1.7+.5),0))
    return D
FPS=30; S.render.fps=FPS; A.animation_data_create()
# what the game is told of, and when (s): a marker on the clip, which the .glb has as an event. fx.NAME@JOINT spawns that prefab of assets/effects/lich.scene there (:floor, below it on the floor). 'done' is when he may go back to what he was doing
EVENTS=dict(cast=[(2.28,'done')], slam=[(HIT,'hit'),(HIT,'fx.slam_ring@staff:floor'),(2.33,'done')], summon=[(1.6,'raise'),(3.6,'release'),(4.55,'done')], hurt=[(.5,'done')],
    combo=[(.52,'swing'),(.78,'swing.end'),(1.02,'swing'),(1.28,'swing.end'),(2.02,'swing'),(2.17,'smash'),(2.17,'fx.smash_ring@staff_top:floor'),(2.2,'swing.end'),(2.96,'swing'),(3.16,'swing.end'),(4.25,'done')],
    thrust=[(.72,'swing'),(.92,'swing.end'),(1.88,'done')], death=[(1.7,'swell'),(GONE,'burst'),(GONE,'fx.death_ring@chest:floor'),(5.3,'dark')])
def bake(clip,T_):
    n=round(T_*FPS); st_={c:[0,0,0,0] for c in CH}; hist=[]; sub=4; dt=1/FPS/sub
    def drive(t,o,i):
        w=2*pi/T_; a=math.atan2(o.y,o.x); lp=1 if clip in LOOP else 0; g=3.2*math.sin(w*t*lp+a*1.0+i*.4)+1.8*math.sin(w*2*t*lp+a*2)
        if clip=='move': g=1.5*g+25*max(0,o.y)+6*min(0,o.y)+2+3*math.sin(w*2*t+i*1.9)   # it streams out behind him
        if clip in KEYS and clip!='cast':
            K=KEYS[clip]; k=keyed(K,t); k0=keyed(K,max(0,t-.06)); v=(k[1]-k0[1])/.06; g+=max(-10,min(18,-v*.05*o.y))+max(-7,min(24,-(k[0]-k0[0])/.06*11))
            if clip in SPEAR: g+=min(24,abs(k[2]-k0[2])/.06*.045)   # his skirts fly out as he turns
            if clip=='slam': g+=20*math.exp(-((t-HIT-.06)/.09)**2)
            if clip=='death': g+=13*ss((t-1.8)/.6)*(1+.4*math.sin(t*21+i))
            if clip=='summon': g+=10*ss((t-.9)/.5)*(1-ss((t-3.5)/.4))*(1+.4*math.sin(t*19+i))
        if clip=='cast':
            k=keyed(CAST,t); k0=keyed(CAST,max(0,t-.06)); v=(k[1]-k0[1])/.06; g+=max(-10,min(16,-v*.05*o.y))+20*math.exp(-((t-TS-.05)/.08)**2)*(1.1-.3*o.y)+4*math.exp(-((t-.6)/.25)**2)
        return g
    loops=4 if clip in LOOP else 1
    if clip in KEYS:
        for i,(c,o) in enumerate(CH.items()): g=drive(0,o,i); st_[c]=[g,0,g*.8,0]
    for L in range(loops):
        hist=[]
        for f in range(n+1):
            hist.append({c:(s[0],s[2]) for c,s in st_.items()})
            if f==n: break
            for q in range(sub):
                t=(f+q/sub)/FPS
                for i,(c,o) in enumerate(CH.items()):
                    s=st_[c]; g=drive(t,o,i); s[1]+=((g-s[0])*42-s[1]*6.5)*dt; s[0]+=s[1]*dt; s[3]+=((s[0]*.8-s[2])*30-s[3]*5)*dt; s[2]+=s[3]*dt
    act=bpy.data.actions.new(clip); A.animation_data.action=act
    for pb in A.pose.bones: pb.rotation_mode='QUATERNION'
    last={}
    for f in range(n+1):
        cl=hist[f]
        if clip in KEYS and clip!='death' and f/n>.85: k=ss((f/n-.85)/.15); cl={c:tuple(x+(y-x)*k for x,y in zip(cl[c],hist[0][c])) for c in cl}
        D=pose(clip,f/FPS,T_,cl); D['staff_top']=D['staff']
        for b in ORDER:
            pb=A.pose.bones[b]; p_=J[b][0]; Mb=D[b]@RESTM[b]; loc=(RESTM[p_].inverted()@RESTM[b]).inverted()@((D[p_]@RESTM[p_]).inverted()@Mb) if p_ else RESTM[b].inverted()@Mb
            l,q,s=loc.decompose()
            if b in last and last[b].dot(q)<0: q=-q
            last[b]=q; pb.location=l; pb.rotation_quaternion=q; pb.scale=s; pb.keyframe_insert('rotation_quaternion',frame=f)
            pb.keyframe_insert('location',frame=f)
            if b=='fire': pb.keyframe_insert('scale',frame=f)
    for at,name in EVENTS.get(clip,()): act.pose_markers.new(name).frame=math.ceil(at*FPS-1e-6) if at==GONE else round(at*FPS)   # he is in pieces from the first frame past GONE
    tr=A.animation_data.nla_tracks.new(); tr.name=clip; tr.strips.new(clip,0,act); tr.mute=True; A.animation_data.action=None
bake('idle',4.0); bake('cast',2.4); bake('move',1.6); bake('slam',2.45); bake('summon',4.7); bake('combo',4.4); bake('thrust',2.0); print('MISS',{c:[x for x in m if max(x[1:])>.03] for c,m in MISS.items()}); bake('hurt',.55); bake('death',6.0)
for pb in A.pose.bones: pb.matrix_basis=Matrix()
# libwgf's own exporter, straight from its build and for this run alone: Blender's settings aren't touched
import tempfile,zipfile,importlib,addon_utils
ADDON=os.path.abspath(os.path.join(args.wgf_home,'tools','libwgf_export.zip')); TMP=tempfile.TemporaryDirectory(prefix='lich-addon-')
zipfile.ZipFile(ADDON).extractall(TMP.name+'/libwgf_export')
bpy.context.preferences.extensions.repos.new(name='lich build',module='lich_build',custom_directory=TMP.name,source='USER')
addon_utils.enable('bl_ext.lich_build.libwgf_export',default_set=True); wgf=importlib.import_module('bl_ext.lich_build.libwgf_export.command')
def out(o,f,clips):
    c=bpy.data.collections.new(o.name); S.collection.children.link(c); c.objects.link(A); c.objects.link(o)
    if wgf.main(['--out',OUT+f,'--collection',c.name,'--clips',clips,'--strict']): raise SystemExit('EXPORT FAILED '+f)
out(shad,lo('lich_shadow.glb','lich_shadow_low.glb'),'none'); out(body,lo('lich.glb','lich_low.glb'),'actions'); S.wgf_export.path='//'+lo('lich.glb','lich_low.glb')   # and the panel's Export writes the same
import json,struct   # an exporter that drops an event says nothing, and he would never strike: so look
g=open(OUT+lo('lich.glb','lich_low.glb'),'rb').read(); g=json.loads(g[20:20+struct.unpack('<I',g[12:16])[0]]); got={a['name']:sum(len(v) if isinstance(v,list) else 1 for v in a.get('extras',{}).values()) for a in g['animations']}
if any(got.get(c)!=len(e) for c,e in EVENTS.items()): raise SystemExit(f'EVENTS LOST {got}')
bpy.context.preferences.filepaths.save_version=0; bpy.ops.wm.save_as_mainfile(filepath=OUT+lo('lich.blend','lich_low.blend'))
if not args.pictures: sys.exit()
# a contact sheet, to check the poses
shad.hide_render=True; W=S.world=bpy.data.worlds.new('w'); W.use_nodes=True; bg=next(n for n in W.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(.03,.04,.07,1)
for loc,c,e in (((-2.5,-3.5,5),(1,.8,.6),700),((3,3,3.5),(.5,.65,1),500),((0,-5,1.5),(1,.9,.8),120)):
    l=bpy.data.lights.new('l','AREA'); l.energy=e; l.color=c; l.size=1; o=bpy.data.objects.new('l',l); o.location=loc; o.rotation_euler=(V((0,0,1.4))-V(loc)).to_track_quat('-Z','Y').to_euler(); S.collection.objects.link(o)
cam=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); S.collection.objects.link(cam); S.camera=cam; cam.location=(-1.2,-7.4,2.2); cam.rotation_euler=(V((0,-.1,1.7))-cam.location).to_track_quat('-Z','Y').to_euler(); cam.data.lens=62
S.render.engine='CYCLES'; S.cycles.samples=24; S.cycles.use_denoising=True; S.render.resolution_x=520; S.render.resolution_y=640
SPD=os.path.abspath(args.pictures)
for i,(c,f) in enumerate((('idle',0),('cast',23),('cast',26))):
    A.animation_data.action=bpy.data.actions[c]
    if hasattr(A.animation_data,'action_slot') and A.animation_data.action_slot is None: A.animation_data.action_slot=bpy.data.actions[c].slots[0]
    S.frame_set(f); S.render.filepath=f'{SPD}/p{i}.png'; bpy.ops.render.render(write_still=True)

STR=dict(death=(3,15,31,40,51,62,70,85,98,101,106,111,116,122,130,150,179))
for c,fs in STR.items():
    for k in fs:
        A.animation_data.action=bpy.data.actions[c]; A.animation_data.action_slot=bpy.data.actions[c].slots[0]; S.frame_set(k); bpy.context.view_layer.update()
        fr,at=V((-4.2,-10.2,4.4)),V((.25,-.3,1.75)); cam.location=fr; cam.rotation_euler=(at-fr).to_track_quat('-Z','Y').to_euler(); S.render.resolution_x=S.render.resolution_y=400; S.cycles.samples=10; S.render.filepath=f'{SPD}/c_{c}_{k}.png'; bpy.ops.render.render(write_still=True)
