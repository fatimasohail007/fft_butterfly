# Radix-2 DIT FFT Butterfly Unit (SystemVerilog)

A fixed-point (Q1.7) Radix-2 Decimation-in-Time FFT butterfly implemented in SystemVerilog, with a self-checking, randomized verification environment (QuestaSim-compatible).

Implements the standard DIT butterfly equations:

```
BW      = B * W
X_top   = A + BW
X_bot   = A - BW
```

where `A`, `B`, `W` are complex numbers in Q1.7 fixed-point format.

---

## 1. Architecture

### 1.1 Datapath

![Datapath block diagram](docs/datapath_block_diagram.png)

The datapath is a 3-stage pipeline:

| Stage | Trigger | Function |
|---|---|---|
| Input capture | `ld_reg` | Registers `A`, `B`, `W` (Q1.7, 8-bit each) |
| Complex multiply | `comb_en` | Computes `BW = B × W` via 4 real multipliers, truncates/rounds/saturates back to Q1.7, and carries `A` forward on a matching delay line |
| Butterfly + output | `out_en` | Computes `A ± BW`, saturates to Q1.7, registers final outputs |

**Complex multiplication** (`M1`–`M4` in the diagram):

```
BW_re = (B_re * W_re) - (B_im * W_im)   = M1 - M2
BW_im = (B_re * W_im) + (B_im * W_re)   = M3 + M4
```

Each multiply produces a 16-bit product (Q2.14); the adder/subtractor combines two of them into a 16-bit intermediate, which is then rounded and rescaled back to Q1.7 (see §3).

### 1.2 Controller FSM

![FSM state diagram](docs/fft_controller_fsm.png)

A 5-state Moore machine sequences the pipeline enables:

```
S_IDLE  --(start==1)--> S_LOAD --> S_COMPUTE --> S_BFLY --> S_DONE --> S_IDLE
```

| State | Outputs asserted | Purpose |
|---|---|---|
| `S_IDLE` | `busy=0` | Wait for `start` |
| `S_LOAD` | `ld_reg=1`, `busy=1` | Latch `A`, `B`, `W` |
| `S_COMPUTE` | `comb_en=1`, `busy=1` | Latch `BW` and delayed `A` |
| `S_BFLY` | `out_en=1`, `busy=1` | Latch final `X_top`, `X_bot` |
| `S_DONE` | `done=1`, `busy=0` | Result valid for one cycle |

Total latency: 4 clock cycles from `start` to `done`. The design is not pipelined for back-to-back butterflies — a new `start` cannot be accepted until the current operation reaches `S_DONE`.

---

## 2. File structure

```
rtl/
  fft_datapath.sv      # multipliers, adder/subtractor, saturation, registers
  fft_controller.sv     # FSM
  fft_butterfly_top.sv  # top-level wrapper
sim/
  fft_butterfly_scoreboard_tb.sv   # self-checking testbench
docs/
  datapath_block_diagram.png
  fft_controller_fsm.mermaid
README.md
```

---

## 3. Fixed-point format: Q1.7

- 8 bits total: 1 sign bit + 7 fractional bits, representing values in `[-1, 0.9921875]`.
- Chosen because the assignment specifies 8-bit inputs, and Q1.7 gives full use of the signed range for values normalized to unit magnitude — standard practice for DSP butterfly stages where inputs/twiddle factors are bounded by ±1.
- **Multiply → rescale:** two Q1.7 operands multiply to a Q2.14 product (16 bits). To bring this back to Q1.7, the result is rounded and right-shifted by 7:
  ```systemverilog
  shifted = (val + 16'sd64) >>> 7;   // round-to-nearest, not floor
  ```
  Adding half an LSB (`64` = `2^6`, half of `2^7`) before the arithmetic shift implements round-to-nearest rather than truncation-toward-negative-infinity, which reduces average rounding error versus a plain `>>>`.
- **Saturation:** after rescaling, the result can still exceed the 8-bit range (see §4), so it is clamped to `[-128, 127]` rather than allowed to wrap.
- The final `A ± BW` addition is done in 9 bits to avoid overflow during the add itself, then saturated back to 8-bit Q1.7 for output.

---

## 4. Bug found during verification, and fix

**Symptom:** initial testbench reported 105/105 passing, but random stimulus was constrained to `±64` (half the Q1.7 range), so the multiplier's saturation path was never exercised.

**Root cause:** `sat_mult()` in `fft_datapath.sv` performed the round-and-shift but returned `shifted[7:0]` unconditionally — a bit-truncation, not a clamp. For large products (e.g. `B_re = W_re = -128`, `B_im = -128`, `W_im = 127`), the rescaled value exceeds `[-128, 127]` and truncation wraps sign, e.g. a true value of `+255` truncates to `-1` instead of saturating to `+127`.

**Fix:**
```systemverilog
function automatic logic signed [7:0] sat_mult(input logic signed [15:0] val);
    logic signed [15:0] shifted;
    shifted = (val + 16'sd64) >>> 7;
    if (shifted > 16'sd127)       return 8'sd127;
    else if (shifted < -16'sd128) return -8'sd128;
    else                          return shifted[7:0];
endfunction
```

**Verification response:**
- Widened randomized stimulus to the full Q1.7 domain (`$urandom_range(0,255) - 128`).
- Added a directed corner case (`Mult_Saturate_Re`) that deliberately forces `BW_re` past the clamp threshold.
- Confirmed the widened/added tests fail against the un-patched RTL, then pass after the fix — evidence that the checker actually exercises the saturation path rather than passing by never reaching it.

---

## 5. Verification environment

- **Structure:** self-checking scoreboard (`fft_butterfly_scoreboard_tb.sv`) with an independent bit-accurate golden model (`golden_sat_mult`, `golden_sat_add`) that recomputes the expected complex butterfly result rather than mirroring the DUT's internal logic.
- **Directed tests:** trivial twiddle factors (`W = 1+j0`, `W = 0-j1`), zero input, positive/negative saturation on the final adder, and the multiplier-saturation corner case above.
- **Randomized tests:** 100 iterations over the full signed Q1.7 range on all six inputs (`A_re, A_im, B_re, B_im, W_re, W_im`).
- **Checking method:** exact bit match against the golden model (stricter than the ±1 LSB tolerance suggested in the assignment spec).
- **Result:** 106/106 passed, 0 failed, 0 warnings.

### Running the sim (QuestaSim)
```tcl
vlib work
vlog rtl/fft_datapath.sv rtl/fft_controller.sv rtl/fft_butterfly_top.sv
vlog sim/fft_butterfly_scoreboard_tb.sv
vsim fft_butterfly_scoreboard_tb
run -all
```

---

## 6. Design justification (summary)

**Q1.7 over other 8-bit formats:** maximizes fractional precision for unit-magnitude DSP values (twiddle factors and normalized samples are bounded by ±1), at the cost of a limited range that requires careful saturation handling — which is precisely what this project's verification effort was built to catch.

**4-multiplier real decomposition for complex multiply:** avoids the 3-multiplier Karatsuba-style trick to keep the datapath directly traceable to the standard `BW = (B_re·W_re − B_im·W_im) + j(B_re·W_im + B_im·W_re)` formula, prioritizing clarity and diagram-to-RTL traceability over gate count, since this is a teaching/verification exercise rather than an area-constrained implementation.

**Round-to-nearest over truncation:** adding a half-LSB bias before the post-multiply right-shift reduces systematic bias in repeated fixed-point rescaling, at the cost of one extra adder — a reasonable tradeoff for an 8-bit datapath where every LSB of accuracy matters.

**Saturating (not wrapping) arithmetic throughout:** both the post-multiply rescale and the final add/subtract clamp to `[-128, 127]` rather than allowing overflow to wrap, consistent with standard DSP practice where a wrapped (sign-flipped) sample is a far worse error than a clipped one.

**Fixed 4-cycle, non-pipelined latency:** the controller processes one butterfly to completion (`busy`/`done` handshake) before accepting the next `start`. This was a deliberate simplicity/traceability choice for this project's scope; a production FFT engine would pipeline multiple butterflies to overlap `S_LOAD` of operation N+1 with `S_BFLY` of operation N.

**Independent golden-model verification over mirrored-logic checking:** the scoreboard recomputes the expected result from the real arithmetic definition (including its own saturation logic) rather than replaying the DUT's internal truncation steps — which is what allowed this environment to actually detect the `sat_mult` saturation bug rather than silently agreeing with it.
