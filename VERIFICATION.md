# Streaming MDF FFT verification

Run the regression from the repository root with Python 3 and Icarus Verilog.

```powershell
python tests/control.py
python tests/run.py --n 1024 --window rect
```

## Numerical results

The test compares the unnormalized forward transform against a Python FFT of the quantized inputs. Each stimulus is replayed with input gaps and must match its uninterrupted result bit for bit. The threshold is 1% normalized RMS error.

| Input | Normalized RMS error |
| --- | ---: |
| Shifted impulse | 0.01641% |
| DC | 0% |
| Complex tone at bin 3 | 0.02043% |
| Random complex, seed 42 | 0.02866% |

## Burst and control checks

The 1024-point rectangular-window simulation ran two four-frame bursts without an intervening reset. The continuous burst took 1,546 cycles and the paused burst took 1,732 cycles as measured by the testbench. Each recorded 502 cycles with simultaneous input and output transfers. Both produced identical bins. The separate control test covers a zero-length burst, reset during a partial frame, start while busy and an all-zero frame.

These are directed RTL simulations. They do not measure FPGA timing or establish exhaustive arithmetic correctness, all transform sizes or every supported window configuration.
