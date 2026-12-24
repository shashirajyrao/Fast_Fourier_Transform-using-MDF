"""No Python packages required. Run from any directory: python tests/run.py."""
import bisect, cmath, math, os, random, shutil, subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'.build'
BUILD.mkdir(exist_ok=True)
def decode(p):
    if p==0: return 0.0
    if p==0x8000: return float('nan')
    sign=-1 if p&0x8000 else 1
    if sign<0: p=(-p)&0xffff
    i=14; bit=(p>>i)&1; run=0
    while i>=0 and (p>>i)&1==bit: run+=1; i-=1
    k=run-1 if bit else -run
    i-=1
    exp=(p>>i)&1 if i>=0 else 0
    i-=1
    frac=(p&((1<<(i+1))-1))/(1<<(i+1)) if i>=0 else 0
    return sign*math.ldexp(1+frac,2*k+exp)
VALUES=[decode(p) for p in range(0x8000)]
def encode(x):
    if x==0: return 0
    a=abs(x); h=min(0x7fff,bisect.bisect_left(VALUES,a)); l=max(1,h-1)
    p=min((l,h),key=lambda p:(abs(VALUES[p]-a),p&1))
    return p if x>0 else (-p)&0xffff
def fft(x):
    if len(x)==1:return x
    a=fft(x[::2]); b=fft(x[1::2]); n=len(x)
    t=[cmath.exp(-2j*math.pi*k/n)*b[k] for k in range(n//2)]
    return [a[k]+t[k] for k in range(n//2)]+[a[k]-t[k] for k in range(n//2)]
def run(cmd,**kw): subprocess.run([str(x) for x in cmd],cwd=BUILD,check=True,**kw)
def main():
    rng=random.Random(42)
    vectors=[[1+0j]+[0j]*1023, [0.125+0j]*1024,
             [0.25*cmath.exp(2j*math.pi*13*n/1024) for n in range(1024)],
             [complex(rng.uniform(-.25,.25),rng.uniform(-.25,.25)) for _ in range(1024)]]
    words=[]; references=[]
    for v in vectors:
        packed=[(encode(z.real)<<16)|encode(z.imag) for z in v]
        quant=[complex(decode(p>>16),decode(p&0xffff)) for p in packed]
        references.append(fft(quant))
        words+=packed*2
    (BUILD/'inputs.mem').write_text(''.join(f'{p:08x}\n' for p in words))
    shutil.copyfile(ROOT/'twiddles.mem',BUILD/'twiddles.mem')
    sources=[ROOT/'tests/frame_tb.v']+[p for p in ROOT.glob('*.v') if p.name!='MDF_tb.v']
    iv=shutil.which('iverilog') or 'C:/iverilog/bin/iverilog.exe'
    vvp=shutil.which('vvp') or 'C:/iverilog/bin/vvp.exe'
    if os.name=='nt':
        # Avoid the Icarus Windows driver pipe problem by separating preprocessing.
        cfg=BUILD/'compile.conf'; env=os.environ.copy(); env['IVERILOG_ICONFIG']=str(cfg)
        run([iv,'-E','-g2012','-s','frame_tb','-o','pre.v',*sources],env=env)
        cfg.write_text('\n'.join('out:sim.vvp' if l.startswith('out:') else l for l in cfg.read_text().splitlines())+'\n')
        lib=Path(iv).resolve().parents[1]/'lib/ivl'
        run([lib/'ivl.exe','-C',cfg,'-C',lib/'vvp.conf','pre.v'])
    else: run([iv,'-g2012','-s','frame_tb','-o','sim.vvp',*sources])
    run([vvp,'sim.vvp'],timeout=900)
    raw=[int(s,16) for s in (BUILD/'actual.hex').read_text().split()]
    assert len(raw)==8192,len(raw)
    for k,name in enumerate(('impulse','DC','tone13','random complex')):
        a=raw[k*2048:k*2048+1024]; b=raw[k*2048+1024:(k+1)*2048]
        assert a==b,f'{name}: gaps changed results'
        actual=[complex(decode(p>>16),decode(p&65535)) for p in a]
        ref=references[k]; error=math.sqrt(sum(abs(a-b)**2 for a,b in zip(actual,ref))/sum(abs(z)**2 for z in ref))
        peak=max(abs(a-b) for a,b in zip(actual,ref))
        print(f'{name}: normalized RMS error={error:.6g}, max absolute error={peak:.6g}; gap equivalence PASS',flush=True)
        assert math.isfinite(error) and error<0.01,(name,error)
    print('PASS: numerical FFT smoke tests (1% normalized RMS limit). Not exhaustive posit compliance.')
if __name__=='__main__': main()
