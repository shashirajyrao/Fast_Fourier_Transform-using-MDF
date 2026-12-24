"""Fast interface corner-case regression: python tests/control.py."""
import os, shutil
from pathlib import Path
from run import ROOT, BUILD, run

(BUILD/'window_posit.mem').write_text('4000\n'*16)
shutil.copyfile(ROOT/'twiddle_posit.mem',BUILD/'twiddle_posit.mem')
iv=shutil.which('iverilog') or 'C:/iverilog/bin/iverilog.exe'
vvp=shutil.which('vvp') or 'C:/iverilog/bin/vvp.exe'
sources=[ROOT/'tests/control_tb.v']+sorted((ROOT/'rtl').glob('*.v'))
flags=['-g2012','-s','control_tb']
if os.name=='nt':
    cfg=BUILD/'compile.conf'; env=os.environ.copy(); env['IVERILOG_ICONFIG']=str(cfg)
    run([iv,'-E',*flags,'-o','pre.v',*sources],env=env,stage='Preprocess')
    cfg.write_text('\n'.join('out:sim.vvp' if s.startswith('out:') else s for s in cfg.read_text().splitlines())+'\n')
    lib=Path(iv).resolve().parents[1]/'lib/ivl'
    run([lib/'ivl.exe','-C',cfg,'-C',lib/'vvp.conf','pre.v'],stage='Compile')
else:
    run([iv,*flags,'-o','sim.vvp',*sources],stage='Compile')
run([vvp,'-i','sim.vvp'],stage='Control checks',timeout=60)
