#!/usr/bin/env python3
"""Create a clean, non-musical 20-second priority alert for Black T."""
import math
import wave
from array import array
from pathlib import Path

SR, SEC = 22050, 20
# Three short, unmistakable pulses in each group. Smooth envelopes prevent clicks.
samples = [0.0] * (SR * SEC)
for group in (0.0, 3.4, 6.8, 10.2, 13.6, 17.0):
    for delay, length in ((0.0, 0.23), (0.36, 0.23), (0.72, 0.58)):
        start = int((group + delay) * SR)
        for i in range(int(length * SR)):
            t = i / SR
            attack = min(1.0, t / 0.025)
            release = min(1.0, (length - t) / 0.075)
            env = (0.5 - 0.5 * math.cos(math.pi * attack)) * (0.5 - 0.5 * math.cos(math.pi * release))
            samples[start + i] += 0.47 * env * (math.sin(2 * math.pi * 760 * t) + 0.15 * math.sin(2 * math.pi * 1520 * t))
out = Path(__file__).resolve().parent.parent / 'AURA/Sounds/black-priority.wav'
out.parent.mkdir(parents=True, exist_ok=True)
with wave.open(str(out), 'wb') as f:
    f.setparams((1, 2, SR, 0, 'NONE', 'not compressed'))
    pcm = array('h', (round(v * 32767) for v in samples))
    import sys
    if sys.byteorder != 'little':
        pcm.byteswap()
    f.writeframes(pcm.tobytes())
print(out)
