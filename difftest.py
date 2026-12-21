import random, subprocess, sys
R="/workspace/scult-odin/sculta-rattle/build/sculta-rattle"
O=sys.argv[1] if len(sys.argv)>1 else "/workspace/scult-odin/odin-cli/sculta-odin-speed"
rng=random.Random(20261221)
def num():
    k=rng.random()
    if k<0.3: return str(rng.randint(1,500))
    if k<0.6: return repr(round(rng.uniform(0.01,200), rng.randint(1,4)))
    if k<0.75: return "%.6g"%rng.uniform(1e-4,1e4)
    if k<0.85: return "%e"%rng.uniform(1e-3,1e3)
    if k<0.9: return rng.choice(["0","-1","nan","inf","-inf","abc","1e-9","1e-10","+3","3."," 2","2 ","0x10","1_000","infinity",""])
    return repr(rng.uniform(-5,5))
def seg(radius_hint=10):
    k=rng.random()
    if k<0.6: return str(rng.randint(0,5000))
    if k<0.85: return "@"+repr(round(rng.uniform(1e-6,2),6))
    return rng.choice(["@0","@-1","@nan","3.5","+8","abc","@1e-20","99999999999999999999"])
cases=[]
for _ in range(700):
    t=rng.choice(["box","frustum","cyl","cylinder","cone","pipe","sphere","torus","revolve","extrude","sweep","bad"])
    if t=="box": c=[t,num(),num(),num()]
    elif t=="frustum": c=[t]+[num() for _ in range(5)]
    elif t in("cyl","cylinder"): c=[t,num(),num(),seg()]
    elif t=="cone": c=[t,num(),num(),num(),seg()]
    elif t=="pipe": c=[t,num(),num(),num(),seg()]
    elif t=="sphere": c=[t,num(),seg(),seg()]
    elif t=="torus": c=[t,num(),num(),seg(),seg()]
    elif t=="revolve":
        m=rng.randint(0,4); pts=[]
        z=-10.0
        for i in range(m):
            z+=rng.uniform(0.5,5); pts+= [num() if rng.random()<0.2 else repr(round(rng.uniform(0.1,20),3)), repr(round(z,3))]
        c=[t,seg()]+pts
    elif t=="extrude":
        n=rng.randint(2,8); pts=[]
        import math
        for i in range(n):
            a=2*math.pi*i/n; pts+=[repr(round(10*math.cos(a),4)), repr(round(10*math.sin(a),4))]
        if rng.random()<0.2: rng.shuffle(pts)
        c=[t,num()]+pts
    elif t=="sweep":
        import math
        n=rng.randint(3,7); pts=[]
        for i in range(n):
            a=2*math.pi*i/n; pts+=[repr(round(10*math.cos(a),4)), repr(round(10*math.sin(a),4))]
        st=[]; z=-5.0
        for i in range(rng.randint(1,4)):
            z+=rng.uniform(0.5,3); st+=[repr(round(rng.uniform(-3,3),3)),repr(round(rng.uniform(-3,3),3)),repr(round(z,3))]
        c=[t]+pts+["--"]+st
    else:
        c=[rng.choice(["sphere","foo","box"])]
    if rng.random()<0.1: c.append("extra")
    cases.append(c)
# fixed edge cases
for c in [[],["box","1","2"],["--version"],["cyl","1","1","3"],["cone","0","0","2","6"],["torus","1","1","6","4"]]: cases.append(c)
mism=0
for c in cases:
    a=subprocess.run([R,*c],capture_output=True,timeout=60)
    b=subprocess.run([O,*c],capture_output=True,timeout=60)
    if (a.returncode,a.stdout,a.stderr)!=(b.returncode,b.stdout,b.stderr):
        mism+=1
        if mism<=15:
            print("MISMATCH",c)
            print("  rust",a.returncode,len(a.stdout),a.stderr[:200])
            print("  odin",b.returncode,len(b.stdout),b.stderr[:200])
            if a.stdout!=b.stdout and a.stdout and b.stdout:
                la=a.stdout.split(b"\n"); lb=b.stdout.split(b"\n")
                for x,y in zip(la,lb):
                    if x!=y: print("   ",x,"|",y); break
print("cases",len(cases),"mismatches",mism)
