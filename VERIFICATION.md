# Verification of the two MDF cores

Run the three commands in the [README](README.md) using Python 3 without optimization so the numerical assertions remain active. Each numerical suite compares 8,192 complex outputs with a Python reference FFT or its bit-identical replay. The reference operates on decoded posit inputs. The limit is 1% normalized RMS error, computed as 100 times the Euclidean norm of the complex residual divided by the norm of the reference spectrum.

| Stimulus | Framed error | Streaming error |
| --- | ---: | ---: |
| Impulse (sample 0 for framed, shifted for streaming) | 0% | 0.01641% |
| DC | 0% | 0% |
| Complex tone (bin 13 for framed, bin 3 for streaming) | 0.02751% | 0.02043% |
| Random complex, seed 42 | 0.02866% | 0.02866% |

## Frame control

In revision 7a9b4b6 the SDF controller stayed in DONE after its first frame. During an input pause in the compute phase it also asserted output valid without an accepted sample. The revised controller returns to ACTIVE, qualifies active phase operations with valid_in, and permits internal draining after the last input. The SDF stage holds the twiddle index during pauses. MDF_top deasserts ready_in until the last output beat.

The following short test checks two frames without reset and pauses the first SDF stage for three cycles at the compute boundary.

```powershell
iverilog -g2012 -s controller_tb -o controller.vvp tests/controller_tb.v FSM_controller.v
vvp controller.vvp
```

The full framed test sends each stimulus twice, with two-cycle gaps on the second copy. It waits for each output frame before beginning the next one. All repeated outputs matched bit for bit.

## Streaming mode

The 1024-point rectangular-window simulation ran two four-frame bursts without an intervening reset. The continuous burst took 1,546 cycles and the paused burst took 1,732 cycles as measured by the testbench. Each recorded 502 cycles with simultaneous input and output transfers. Both produced identical bins. The separate control test covers a zero-length burst, reset during a partial frame, start while busy and an all-zero frame.

These are directed RTL simulations. They do not measure FPGA timing or establish exhaustive arithmetic correctness, all transform sizes or every supported window configuration.
