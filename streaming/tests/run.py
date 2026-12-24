"""No Python packages required. Run from any directory: python tests/run.py."""
import argparse, json, bisect, cmath, math, os, random, shutil, subprocess, tempfile, time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'.build'
BUILD.mkdir(exist_ok=True)
BUILD=Path(tempfile.mkdtemp(prefix='run-',dir=BUILD))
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
def run(cmd, *, stage, timeout=180, **kw):
    print(f'[{stage}] Starting',flush=True)
    started=time.monotonic()
    with subprocess.Popen([str(x) for x in cmd],cwd=BUILD,**kw) as proc:
        try:
            while True:
                try:
                    code=proc.wait(timeout=10)
                    break
                except subprocess.TimeoutExpired:
                    elapsed=time.monotonic()-started
                    output_bytes=sum(p.stat().st_size for p in BUILD.glob('actual*.hex'))
                    progress=f'; captured output: {output_bytes} bytes' if output_bytes else ''
                    print(f'[{stage}] Still running: {elapsed:.0f}s{progress}',flush=True)
                    if elapsed>=timeout:
                        raise TimeoutError(f'{stage} exceeded {timeout}s. Files: {BUILD}')
            if code:
                raise subprocess.CalledProcessError(code,cmd)
        except BaseException:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
            raise
    print(f'[{stage}] Finished in {time.monotonic()-started:.1f}s',flush=True)
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--n',type=int,default=1024,choices=(16,32,64,128,256,512,1024))
    parser.add_argument('--window',choices=('rect','hann'),default='rect')
    args=parser.parse_args(); n=args.n
    print(f'Posit16 es=1 paper adaptation: N={n}, window={args.window}; {BUILD}',flush=True)
    rng=random.Random(42)
    impulse=[0j]*n; impulse[n//3]=1
    vectors=[impulse,[.125+0j]*n,
             [.25*cmath.exp(2j*math.pi*3*i/n) for i in range(n)],
             [complex(rng.uniform(-.25,.25),rng.uniform(-.25,.25)) for _ in range(n)]]
    window=[encode(.5-.5*math.cos(2*math.pi*i/(n-1))) if args.window=='hann' else 0x4000 for i in range(n)]
    words=[]; references=[]
    for v in vectors:
        packed=[(encode(z.real)<<16)|encode(z.imag) for z in v]
        quant=[complex(decode(p>>16),decode(p&0xffff))*decode(w) for p,w in zip(packed,window)]
        references.append(fft(quant)); words+=packed
    (BUILD/'inputs.mem').write_text(''.join(f'{p:08x}\n' for p in words))
    (BUILD/'window_posit.mem').write_text(''.join(f'{w:04x}\n' for w in window))
    tw=[]
    for i in range(1024):
        z=cmath.exp(-2j*math.pi*i/1024)
        re=0 if abs(z.real)<1e-14 else encode(z.real)
        im=0 if abs(z.imag)<1e-14 else encode(z.imag)
        tw.append((re<<16)|im)
    (BUILD/'twiddle_posit.mem').write_text(''.join(f'{p:08x}\n' for p in tw))
    sources=[ROOT/'tests/paper_tb.v']+sorted((ROOT/'rtl').glob('*.v'))
    iv=shutil.which('iverilog') or 'C:/iverilog/bin/iverilog.exe'
    vvp=shutil.which('vvp') or 'C:/iverilog/bin/vvp.exe'
    flags=['-g2012','-s','paper_tb',f'-Ppaper_tb.N={n}',f'-Ppaper_tb.WINDOW={int(args.window=="hann")}']
    if os.name=='nt':
        cfg=BUILD/'compile.conf'; env=os.environ.copy(); env['IVERILOG_ICONFIG']=str(cfg)
        run([iv,'-E',*flags,'-o','pre.v',*sources],env=env,stage='Preprocess')
        cfg.write_text('\n'.join('out:sim.vvp' if l.startswith('out:') else l for l in cfg.read_text().splitlines())+'\n')
        lib=Path(iv).resolve().parents[1]/'lib/ivl'
        run([lib/'ivl.exe','-C',cfg,'-C',lib/'vvp.conf','pre.v'],stage='Compile')
    else: run([iv,*flags,'-o','sim.vvp',*sources],stage='Compile')
    run([vvp,'-i','sim.vvp'],timeout=900,stage='Simulate')
    actual0=(BUILD/'actual0.hex').read_text().split()
    actual1=(BUILD/'actual1.hex').read_text().split()
    assert len(actual0)==4*n and actual0==actual1,'Gap equivalence/count failed'
    metrics=[]
    for f,name in enumerate(('shifted impulse','DC','tone3','random complex')):
        packed=[int(s,16) for s in actual0[f*n:(f+1)*n]]
        actual=[complex(decode(p>>16),decode(p&65535)) for p in packed]
        ref=references[f]
        error=math.sqrt(sum(abs(a-b)**2 for a,b in zip(actual,ref))/sum(abs(z)**2 for z in ref))
        peak=max(abs(a-b) for a,b in zip(actual,ref))
        print(f'{name}: normalized RMS={error:.6g}, max error={peak:.6g}',flush=True)
        assert math.isfinite(error) and error<.01,(name,error)
        metrics.append(dict(test=name,nrms=error,max_error=peak))
    result=dict(n=n,window=args.window,frames=8,samples=8*n,gap_equivalence=True,metrics=metrics)
    (BUILD/'results.json').write_text(json.dumps(result,indent=2))
    report=ROOT/'reports'; report.mkdir(exist_ok=True)
    (report/f'n{n}_{args.window}.json').write_text(json.dumps(result,indent=2))
    # Export manually readable complex results without interpreting posit as integers.
    rows=['frame,bin,hex,real,imaginary']
    for index,word in enumerate(actual0):
        p=int(word,16); rows.append(f'{index//n},{index%n},{word},{decode(p>>16):.12g},{decode(p&65535):.12g}')
    (BUILD/'actual_decimal.csv').write_text('\n'.join(rows)+'\n')
    print('PASS: eight frames, overlap, gap equivalence and numerical FFT (<1% NRMS).',flush=True)
    print(f'Decimal output: {BUILD / "actual_decimal.csv"}',flush=True)
if __name__=='__main__': main()
