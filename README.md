# Four-lane MDF FFT in Verilog

Both designs compute an unnormalized forward FFT with four complex samples per input beat. Each 32-bit word contains two posit(16, es=1) values. Bits 31 through 16 hold the real component and bits 15 through 0 hold the imaginary component.

| Design | Top | When to use it |
| --- | --- | --- |
| [Framed](MDF_top.v) | MDF_top | One 1024-sample frame at a time, with input pauses and no reset between frames |
| [Streaming](streaming/README.md) | paper_fft_top | Bursts of consecutive frames with overlapping input and output, configurable length and optional windowing |

Compile one source set at a time. The streaming directory contains its own arithmetic modules with names also used by the framed core.

## Run the tests

Install Python 3 and Icarus Verilog with iverilog and vvp on PATH. The Python scripts use the standard library. From the repository root in VS Code or a terminal, run each command separately.

```powershell
python tests/run.py
python streaming/tests/control.py
python streaming/tests/run.py --n 1024 --window rect
```

The numerical tests compare every output bin with a reference FFT of the quantized inputs. Each test repeats four frames with pauses and requires bit-for-bit agreement with the uninterrupted run. The normalized RMS error threshold is 1%. See [verification results](VERIFICATION.md).

The framed test writes input and output words to .build/inputs.mem and .build/actual.hex. The streaming test prints the path to a decimal CSV under streaming/.build/. Simulation products are excluded from version control.

## Framed interface

1. Assert active-low reset, then release it before driving data.
2. On each rising edge with both valid_in and ready_in high, din0_in through din3_in transfer four consecutive samples. A frame requires 256 accepted beats. Hold pending data stable while ready_in is low.
3. After the final input beat, ready_in stays low while the transform drains. Sample dout1 through dout4 on each rising edge with valid_out high. These are four consecutive bins in natural order. The receiver must accept all 256 output beats.
4. Start the next frame when ready_in returns high. No additional reset is required.

**Integration change** — ready_in is a new output. Use named port connections and observe ready_in before advancing the input stream. The original MDF_tb.v remains a single-frame sine demonstration. Use tests/frame_tb.v with tests/run.py for numerical checks.

## Data path

Four 256-point SDF lanes feed per-lane reorder buffers, cross-lane twiddle multiplication, two butterfly stages and a final transpose buffer. The framed design uses twiddles.mem in the simulation working directory. The streaming version has a separate burst controller, delay banks, coefficient files and two output banks. See its [interface guide](streaming/README.md) before switching designs.

The tests cover RTL simulation. FPGA resource use, timing closure, and exhaustive posit rounding remain unverified.
