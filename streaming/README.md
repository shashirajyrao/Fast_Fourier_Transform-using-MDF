# Paper-based MDF FFT, adapted to posit(16, es=1)

This is a new FFT-only implementation based on the MDF dataflow in Figures 4(c),
6(b), and 7 and Sections II-B / III-C of Juhua Chen, Zongpei Fu and Wenbin Ye,
"A Low-Cost Energy-Efficient FFT-CNN Processor for Versatile mmWave Radar in IoT
Applications", IEEE TCAS-I 73(1), January 2026, DOI 10.1109/TCSI.2025.3599850.

It preserves the user's posit arithmetic: each 32-bit complex word contains a
posit16 es=1 real component in bits 31:16 and imaginary component in bits 15:0.
There is no IEEE floating-point or fixed-point reinterpretation. The forward
FFT is unnormalized (no 1/N scale). Posit arithmetic RTL is inherited from the
user's existing MDF repository; it is not claimed to be exhaustively verified.

## Run and view results

From the streaming directory in a VS Code PowerShell terminal:

```powershell
python tests/run.py --n 1024 --window rect
python tests/run.py --n 1024 --window hann
python tests/control.py
```

A quick smaller test is `python tests/run.py --n 64`. Python 3 and Icarus Verilog
are required; no Python third-party packages are needed. On Windows, the script
separates preprocessing and compilation to avoid the Icarus driver pipe issue.
It prints progress and uses a separate `.build/run-*` folder for each run.

The run folder contains `actual0.hex`, `actual1.hex`, and `actual_decimal.csv`.
The CSV has frame, frequency-bin, packed hex, real and imaginary columns.
`actual0` is the continuous-input burst; `actual1` repeats it with input gaps.
Successful numerical summaries are also saved in `reports/`.

## Paper mapping and deliberate differences

```mermaid
flowchart LR
 I[Four natural-order samples] --> C[Burst and common-enable control]
 C --> S[Four posit SDF lanes: window multiply then eight feedback stages]
 S --> T[Cross-lane rotation using bit-reversed bin index]
 T --> B[Two registered butterfly levels]
 B --> R[Two-bank natural-order output reorder]
 R --> O[Four consecutive complex bins]
```

| Paper FFT feature | This implementation |
|---|---|
| Four SDF paths, N/4-point FFT per path | Four `LANE` instances in `paper_fft_top.v` |
| Eight BF stages per lane at N=1024 | Eight registered `paper_sdf_stage` instances per lane |
| Multiply before BF; first multiplier used for windowing | First stage multiplies by the window; later stages apply the preceding BF's deferred twiddle before the next BF |
| Delay depths 128,64,32,16,8,4,2,1 | Same depths at N=1024 |
| Early delay buffers built from 32-word banks | Four, two, one, one banks per lane; 32 banks total at N=1024 |
| Late delay buffers implemented as shift registers | Depths 8,4,2,1 per lane |
| Input/output share feedback storage | Continuous periodic fill/compute schedule; older differences drain while new samples fill |
| Last two butterfly levels combine four paths | Registered cross-lane rotation, pairwise BF, then final four-point combination |
| Output reorder / data RAM | Actual bit-reversed bin index drives cross-lane twiddles; final outputs reorder into two frame banks |
| Integer 16-bit component arithmetic and 8-bit multiplier decomposition | Replaced with existing posit16 es=1 add/subtract/multiply blocks |
| RDMPE shared between CNN and FFT | FFT behavior only; no CNN mode, MAC sharing, or full dual-mode RDMPE implementation |
| Radar magnitude/log2 post-processing | Not part of this complex-output FFT core |

The two output frame banks are an implementation choice for overlapping frame
reorder and output. The paper does not specify enough cycle-level reorder logic
to claim an exact reproduction of its memory scheduling.

For each lane the four small delays require (8+4+2+1)*4 = 60 bytes; four lanes
require 240 bytes. The paper's 60-byte wording describes that depth sum but is
ambiguous about replication. This RTL explicitly instantiates all four lanes.
The larger banks reserve 4,096 bytes total, including unused half of each
16-deep stage's 32-word bank. The additional two-frame output store is 8,192
bytes at N=1024. These are logical storage capacities, not measured FPGA BRAMs.

## Interface and scheduling

Top module: `paper_fft_top`, parameters `N` (power of two, 16..1024) and
`WINDOW` (0 rectangular/unity, 1 coefficient ROM). Parameter N is selected at
elaboration, not changed at run time. The test runner generates matching ROMs.

1. Apply synchronous active-low reset (`rst_n=0` across a rising edge).
2. While `busy=0`, pulse `start` with a stable nonzero `frame_count`.
3. Each `valid_in && ready_in` edge accepts samples x[4k]..x[4k+3].
4. Send exactly `frame_count*N/4` beats. Frame boundaries introduce no input
   stall. Gaps pause all stages via one common enable, including output reads.
5. After the last input, zero tokens automatically flush the feedback paths.
   Extra computed results are suppressed; only the requested frames emerge.
6. Each `valid_out` edge transfers four consecutive bins, starting at
   `output_bin`, from `output_frame` (both zero-based). There is no output-ready
   input: the receiver must accept every valid beat. Outputs are in natural order.
7. `output_last` marks the final beat of the entire burst. `done` pulses after
   that edge and `busy` clears. Another burst can start without reset.

`start` while busy is ignored. `frame_count=0` produces a done pulse with no
data. Reset aborts a burst. The inherited memories do not need clearing: all
locations are written before being consumed as valid after a new launch.

The first frame has startup/reorder latency. Once running, a continuous input
burst accepts four samples per cycle across frame boundaries. This is distinct
from the original version, which waited for each whole frame to finish.

## Numerical choices and verification scope

The runner generates 1024-root complex twiddles rounded to nearest representable
posit16 es=1 (ties to even encoded LSB), with exact zeros at quadrants. It uses
the appropriate stride for smaller transforms. Rectangular windowing is an
exact unity bypass; Hann uses w[n]=0.5-0.5*cos(2*pi*n/(N-1)), rounded to posit.
The paper does not specify its exact window coefficients; Hann is an explicit
choice for this adaptation. Window coefficients are read from `window_posit.mem`.
Twiddles are read from `twiddle_posit.mem` in the simulation working directory.
The root folder includes default 1024-point twiddle and rectangular-window ROM
files for standalone RTL integration. Hann test ROMs are generated in each run
folder; use the matching window file when integrating a window-enabled instance.

Tests compare against an independent Python FFT of decoded, quantized input
and window coefficients. Each burst contains shifted impulse, DC, complex tone,
and deterministic random complex input. The full burst is repeated with gaps
without resetting. Assertions check count, metadata, last flag, unknown output,
and actual simultaneous input/output activity. The two bursts must match bit
for bit. Numerical acceptance is <1% normalized RMS error for every frame;
measured results are recorded, not assumed.
The separate fast control test covers a zero-length burst, reset during a
partial frame, an ignored start while busy, and a single all-zero frame.

## Limits

This is a paper-based posit adaptation, not the authors' RTL. Coefficient ROMs,
reorder RAM ports, handshake and exact stage registers are implementation choices.
No CNN controller, shared WRAM, magnitude/log2 FMAP pipeline, or claimed paper
resource/power results are included. RAMs currently use asynchronous reads;
the output RAM has four read ports in RTL, so BRAM inference is not guaranteed.
The stage output registers break inter-stage paths, but a stage still contains
posit multiplication and addition. Synthesis, place/route, Fmax and power remain
to be measured. No FPGA clock-frequency claim follows from simulation time.

The [framed core](../README.md) uses a different interface. Compile the two source sets separately.
