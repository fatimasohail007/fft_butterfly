## Design justification 

**Q1.7 over other 8-bit formats:** maximizes fractional precision for unit-magnitude DSP values (twiddle factors and normalized samples are bounded by ±1), at the cost of a limited range that requires careful saturation handling — which is precisely what this project's verification effort was built to catch.

**4-multiplier real decomposition for complex multiply:** avoids the 3-multiplier Karatsuba-style trick to keep the datapath directly traceable to the standard `BW = (B_re·W_re − B_im·W_im) + j(B_re·W_im + B_im·W_re)` formula, prioritizing clarity and diagram-to-RTL traceability over gate count, since this is a teaching/verification exercise rather than an area-constrained implementation.

**Round-to-nearest over truncation:** adding a half-LSB bias before the post-multiply right-shift reduces systematic bias in repeated fixed-point rescaling, at the cost of one extra adder — a reasonable tradeoff for an 8-bit datapath where every LSB of accuracy matters.

**Saturating (not wrapping) arithmetic throughout:** both the post-multiply rescale and the final add/subtract clamp to `[-128, 127]` rather than allowing overflow to wrap, consistent with standard DSP practice where a wrapped (sign-flipped) sample is a far worse error than a clipped one.

**Fixed 4-cycle, non-pipelined latency:** the controller processes one butterfly to completion (`busy`/`done` handshake) before accepting the next `start`. This was a deliberate simplicity/traceability choice for this project's scope; a production FFT engine would pipeline multiple butterflies to overlap `S_LOAD` of operation N+1 with `S_BFLY` of operation N.

**Independent golden-model verification over mirrored-logic checking:** the scoreboard recomputes the expected result from the real arithmetic definition (including its own saturation logic) rather than replaying the DUT's internal truncation steps — which is what allowed this environment to actually detect the `sat_mult` saturation bug rather than silently agreeing with it.
