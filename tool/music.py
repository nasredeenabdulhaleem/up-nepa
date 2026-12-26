"""The music of UP NEPA!, written as notes and played by tool/synth.py.

An original groove at about 116 beats a minute, eight bars long. The night
music is a minor-key afrobeat vamp split into layers that all have exactly
the same length, so the game can start them together and fade each one in
and out: bed, percussion, bass, guitar, and a tense layer for the boss.
The bright music (after UP NEPA!) is a major-key highlife variation of the
same groove, as one finished mix.

Everything that rings past the end of the loop is folded back in at the
start, so the loops have no seam.
"""

import math
import random

from synth import (TAU, biquad, decay, hp1, hz, lp1, mix, noise, partials, reverb, sat, swell, tone)

SR = 32000
STEP = 4140  # samples in a sixteenth note: 115.9 beats a minute
BARS = 8
STEPS = BARS * 16
LENGTH = STEPS * STEP  # 16.56 seconds


# ── Instruments ─────────────────────────────────────────────────────────────

def guitar(freq, seconds, muted=False):
    """A bright plucked string, picked near the bridge."""
    ring = 0.22 if muted else 1.1
    parts = []
    for k in range(1, 13):
        level = abs(math.sin(k * math.pi * 0.19)) / k
        parts.append((k * (1.0 + 0.00012 * k * k), level, ring / (1.0 + 0.22 * k)))
    x = partials(SR, freq, seconds, parts, attack=0.0015)
    # A second string a hair sharp makes it shimmer like a clean electric.
    y = partials(SR, freq * 1.004, seconds, parts[:6], attack=0.003)
    mix(x, y, gain=0.45)
    return x


def marimba(freq, seconds=0.5):
    return partials(SR, freq, seconds, [(1, 1.0, 0.45), (3.93, 0.32, 0.12), (9.2, 0.10, 0.05)], attack=0.002)


def kalimba(freq, seconds=1.2):
    return partials(SR, freq, seconds, [(1, 1.0, 1.0), (2.0, 0.12, 0.5), (5.42, 0.22, 0.16), (8.9, 0.06, 0.07)],
                    attack=0.003)


def bass(freq, seconds):
    x = partials(SR, freq, seconds, [(1, 1.0, 0.7), (2, 0.55, 0.45), (3, 0.3, 0.3), (4, 0.14, 0.2), (5, 0.07, 0.15)],
                 attack=0.004)
    return sat(x, 1.6)


def pad(freq, seconds, attack=0.5, release=0.6):
    """A soft held note: two voices slightly apart in pitch."""
    n = int(SR * seconds)
    out = [0.0] * n
    for cents, level in ((-5, 0.5), (5, 0.5)):
        f = freq * 2.0 ** (cents / 1200.0)
        a = tone(SR, seconds, f, shape='sine')
        b = tone(SR, seconds, f * 2.0, shape='sine')
        c = tone(SR, seconds, f, shape='tri')
        for i in range(n):
            out[i] += level * (a[i] * 0.7 + b[i] * 0.12 + c[i] * 0.18)
    return swell(out, SR, attack, release)


class Kit:
    """Drum and percussion hits, each made once and reused."""

    def __init__(self, rng):
        self.shakers = []
        for q in (7200, 6400, 8000):
            x = biquad(noise(int(SR * 0.09), rng), SR, 'bp', q, 1.1)
            x = hp1(x, SR, 3500)
            self.shakers.append(decay(x, SR, 0.07, attack=0.008))
        self.kick = decay(tone(SR, 0.32, 150, 46, 'sine'), SR, 0.26, attack=0.002)
        click = decay(lp1(noise(int(SR * 0.01), rng), SR, 3000), SR, 0.008, attack=0.0005)
        mix(self.kick, click, gain=0.35)
        self.kick = sat(self.kick, 1.4)
        rim = partials(SR, 1720, 0.07, [(1, 1.0, 0.05), (0.26, 0.7, 0.04), (2.3, 0.3, 0.03)], attack=0.0005)
        mix(rim, decay(hp1(noise(int(SR * 0.02), rng), SR, 2500), SR, 0.015, attack=0.0005), gain=0.5)
        self.rim = rim
        self.bell_hi = partials(SR, 1010, 0.35, [(1, 1.0, 0.3), (1.5, 0.55, 0.24), (2.76, 0.3, 0.14), (4.07, 0.16, 0.08)],
                                attack=0.001)
        self.bell_lo = partials(SR, 760, 0.38, [(1, 1.0, 0.33), (1.5, 0.55, 0.26), (2.76, 0.3, 0.15), (4.07, 0.16, 0.09)],
                                attack=0.001)
        self.conga_hi = self._conga(310, rng)
        self.conga_lo = self._conga(215, rng)
        self.tom = sat(decay(tone(SR, 0.4, 150, 82, 'sine'), SR, 0.3, attack=0.002), 1.5)
        mix(self.tom, decay(lp1(noise(int(SR * 0.03), rng), SR, 1800), SR, 0.02, attack=0.001), gain=0.4)
        clap = [0.0] * int(SR * 0.16)
        for k, at in enumerate((0.0, 0.011, 0.023)):
            burst = biquad(noise(int(SR * 0.12), rng), SR, 'bp', 1500 + 150 * k, 1.4)
            mix(clap, decay(burst, SR, 0.03 if k < 2 else 0.11, attack=0.001), at=int(at * SR))
        self.clap = clap
        self.heart = decay(tone(SR, 0.3, 92, 58, 'sine'), SR, 0.24, attack=0.006)

    @staticmethod
    def _conga(freq, rng):
        x = decay(tone(SR, 0.28, freq * 1.25, freq, 'sine'), SR, 0.2, attack=0.0015)
        y = partials(SR, freq * 2.02, 0.12, [(1, 0.3, 0.08)], attack=0.001)
        mix(x, y)
        slap = decay(biquad(noise(int(SR * 0.03), rng), SR, 'bp', 2200, 1.0), SR, 0.02, attack=0.0005)
        mix(x, slap, gain=0.35)
        return x


# ── The notes ───────────────────────────────────────────────────────────────

DARK_CHORDS = ['Am', 'Am2', 'D', 'D2', 'Am', 'Am2', 'F', 'E']

DARK_BASS = {
    'Am': [(0, 'A2', 3), (3, 'A2', 2), (6, 'C3', 2), (8, 'D3', 2), (10, 'E3', 3), (13, 'G2', 2)],
    'Am2': [(0, 'A2', 3), (3, 'A2', 2), (6, 'G2', 2), (8, 'A2', 3), (11, 'C3', 2), (14, 'E3', 2)],
    'D': [(0, 'D3', 3), (3, 'D3', 2), (6, 'A2', 2), (8, 'C3', 2), (10, 'D3', 3), (13, 'C3', 2)],
    'D2': [(0, 'D3', 3), (3, 'D3', 2), (6, 'F#3', 2), (8, 'A3', 3), (11, 'G3', 2), (14, 'E3', 2)],
    'F': [(0, 'F2', 3), (3, 'F2', 2), (6, 'A2', 2), (8, 'C3', 2), (10, 'F3', 3), (13, 'C3', 2)],
    'E': [(0, 'E3', 3), (3, 'E3', 2), (6, 'B2', 2), (8, 'D3', 2), (10, 'E3', 2), (12, 'G#2', 2), (14, 'E3', 2)],
}

DARK_GUITAR = {
    'Am': [(0, 'E5'), (2, 'G5'), (3, 'E5'), (5, 'D5'), (6, 'C5'), (8, 'A4'), (10, 'C5'), (11, 'D5'), (13, 'E5'),
           (14, 'G5')],
    'Am2': [(0, 'A5'), (2, 'G5'), (3, 'E5'), (5, 'G5'), (6, 'E5'), (8, 'D5'), (10, 'C5'), (12, 'A4'), (14, 'C5')],
    'D': [(0, 'F#5'), (2, 'A5'), (3, 'F#5'), (5, 'E5'), (6, 'D5'), (8, 'C5'), (10, 'D5'), (11, 'E5'), (13, 'F#5'),
          (14, 'A5')],
    'D2': [(0, 'A5'), (2, 'F#5'), (3, 'D5'), (5, 'F#5'), (6, 'E5'), (8, 'C5'), (10, 'D5'), (12, 'A4'), (14, 'C5')],
    'F': [(0, 'F5'), (2, 'A5'), (3, 'F5'), (5, 'E5'), (6, 'C5'), (8, 'A4'), (10, 'C5'), (11, 'F5'), (13, 'E5'),
          (14, 'C5')],
    'E': [(0, 'E5'), (2, 'G#5'), (3, 'B5'), (5, 'G#5'), (6, 'E5'), (8, 'D5'), (10, 'E5'), (11, 'G#5'), (12, 'B5'),
          (14, 'D5')],
}

DARK_CHANK = {
    'Am': ['C4', 'E4', 'G4'], 'Am2': ['C4', 'E4', 'A4'], 'D': ['C4', 'E4', 'F#4'], 'D2': ['D4', 'F#4', 'A4'],
    'F': ['C4', 'F4', 'A4'], 'E': ['D4', 'E4', 'G#4'],
}

DARK_PAD = {
    'Am': ['A3', 'E4', 'G4', 'C5'], 'Am2': ['A3', 'E4', 'G4', 'C5'], 'D': ['A3', 'D4', 'F#4', 'C5'],
    'D2': ['A3', 'D4', 'F#4', 'C5'], 'F': ['A3', 'C4', 'F4', 'E5'], 'E': ['G#3', 'D4', 'E4', 'B4'],
}

# Sparse thumb-piano notes over the night bed, one list per bar.
BED_KALIMBA = [
    [(0, 'A4'), (6, 'E5'), (10, 'C5')],
    [(4, 'G4'), (8, 'A4')],
    [(0, 'F#4'), (6, 'D5'), (10, 'A4')],
    [(4, 'C5'), (8, 'D5'), (14, 'E5')],
    [(0, 'A4'), (6, 'E5'), (10, 'G5')],
    [(4, 'E5'), (8, 'C5')],
    [(0, 'F4'), (6, 'C5'), (10, 'A4')],
    [(4, 'G#4'), (8, 'B4'), (12, 'E5')],
]

BOSS_ROOT = {'Am': 'A2', 'Am2': 'A2', 'D': 'D3', 'D2': 'D3', 'F': 'F2', 'E': 'E2'}
BOSS_OSTINATO = {
    'Am': ['A3', 'A3', 'C4', 'A3', 'E4', 'A3', 'C4', 'Bb3'],
    'Am2': ['A3', 'A3', 'C4', 'A3', 'E4', 'A3', 'D#4', 'E4'],
    'D': ['D4', 'D4', 'F4', 'D4', 'A3', 'D4', 'F4', 'Eb4'],
    'D2': ['D4', 'D4', 'F4', 'D4', 'A4', 'D4', 'G#4', 'A4'],
    'F': ['F3', 'F3', 'A3', 'F3', 'C4', 'F3', 'A3', 'B3'],
    'E': ['E3', 'E3', 'G#3', 'E3', 'B3', 'E3', 'F4', 'E4'],
}

BRIGHT_CHORDS = ['A', 'A2', 'D', 'D2', 'A', 'E', 'D', 'E2']

BRIGHT_GUITAR = {
    'A': [(0, 'C#5', 'E5'), (2, 'E5'), (3, 'A5'), (5, 'E5'), (6, 'C#5', 'E5'), (8, 'D5', 'F#5'), (10, 'C#5', 'E5'),
          (12, 'A4'), (14, 'B4', 'D5')],
    'A2': [(0, 'C#5', 'E5'), (2, 'E5'), (3, 'A5'), (5, 'F#5'), (6, 'E5'), (8, 'C#5'), (10, 'B4'), (11, 'C#5'),
           (12, 'E5'), (14, 'A5')],
    'D': [(0, 'D5', 'F#5'), (2, 'F#5'), (3, 'A5'), (5, 'F#5'), (6, 'D5', 'F#5'), (8, 'E5', 'G5'), (10, 'D5', 'F#5'),
          (12, 'A4'), (14, 'C#5', 'E5')],
    'D2': [(0, 'D5', 'F#5'), (2, 'A5'), (3, 'B5'), (5, 'A5'), (6, 'F#5'), (8, 'D5'), (10, 'E5'), (11, 'F#5'),
           (12, 'A5'), (14, 'F#5')],
    'E': [(0, 'G#4', 'B4'), (2, 'B4'), (3, 'E5'), (5, 'B4'), (6, 'G#4', 'B4'), (8, 'A4', 'C#5'), (10, 'B4', 'D5'),
          (12, 'E5'), (14, 'G#5')],
    'E2': [(0, 'G#4', 'B4'), (2, 'B4'), (3, 'E5'), (5, 'G#5'), (6, 'B5'), (8, 'G#5'), (10, 'E5'), (11, 'D5'),
           (12, 'B4'), (14, 'D5')],
}

BRIGHT_BASS = {
    'A': [(0, 'A2', 3), (4, 'E3', 2), (6, 'A3', 2), (8, 'A2', 2), (10, 'C#3', 2), (12, 'E3', 2), (14, 'F#3', 2)],
    'D': [(0, 'D3', 3), (4, 'A2', 2), (6, 'D3', 2), (8, 'D3', 2), (10, 'F#3', 2), (12, 'A3', 2), (14, 'F#3', 2)],
    'E': [(0, 'E3', 3), (4, 'B2', 2), (6, 'E3', 2), (8, 'E3', 2), (10, 'G#3', 2), (12, 'B3', 2), (14, 'G#3', 2)],
}

BRIGHT_SKANK = {'A': ['A3', 'C#4', 'E4'], 'D': ['A3', 'D4', 'F#4'], 'E': ['G#3', 'B3', 'E4']}

BRIGHT_MARIMBA = [
    [(0, 'E6'), (3, 'C#6'), (6, 'A5'), (8, 'B5'), (10, 'C#6'), (12, 'E6')],
    [(4, 'F#6'), (6, 'E6'), (8, 'C#6'), (12, 'A5')],
    [(0, 'F#6'), (3, 'D6'), (6, 'A5'), (8, 'B5'), (10, 'D6'), (12, 'F#6')],
    [(4, 'A6'), (6, 'F#6'), (8, 'E6'), (12, 'D6')],
    [(0, 'E6'), (3, 'C#6'), (6, 'A5'), (8, 'B5'), (10, 'C#6'), (12, 'E6')],
    [(0, 'B5'), (3, 'E6'), (6, 'G#6'), (8, 'E6'), (12, 'B5')],
    [(0, 'A6'), (2, 'F#6'), (4, 'D6'), (6, 'F#6'), (8, 'A6'), (12, 'F#6')],
    [(0, 'G#6'), (2, 'E6'), (4, 'B5'), (6, 'E6'), (8, 'G#6'), (10, 'B6'), (12, 'E6')],
]


# ── Putting notes on the loop ───────────────────────────────────────────────

class Loop:
    def __init__(self, seed):
        self.buf = [0.0] * LENGTH
        self.rng = random.Random(seed)

    def put(self, bar, step, sound, level=1.0, loose=0.003):
        """Place a sound on a sixteenth, a few thousandths of a second early
        or late and a little louder or softer, as a player would."""
        at = (bar * 16 + step) * STEP + int(self.rng.uniform(-loose, loose) * SR)
        mix(self.buf, sound, at=at, gain=level * self.rng.uniform(0.88, 1.0), wrap=True)

    def done(self, wet=0.0, room=0.78):
        if wet > 0:
            self.buf = reverb(self.buf, SR, wet=wet, room=room, wrap=True)
        return self.buf


def _percussion(loop, kit, bright=False):
    for bar in range(BARS):
        last = bar == BARS - 1
        for step in range(16):
            level = 0.55 if step % 4 == 0 else (0.42 if step % 2 == 0 else 0.26)
            if step % 4 == 2:
                level = 0.5
            loop.put(bar, step, kit.shakers[step % 3], level, loose=0.004)
        for step in (0, 3, 6, 10, 12):
            loop.put(bar, step, kit.bell_lo if step in (6, 12) else kit.bell_hi, 0.42)
        kicks = (0, 4, 8, 12) if bright else (0, 7, 10)
        for step in kicks:
            loop.put(bar, step, kit.kick, 0.9 if step in (0, 8) else 0.7, loose=0.001)
        for step in (4, 12):
            loop.put(bar, step, kit.clap if bright else kit.rim, 0.5 if bright else 0.6)
        if last:
            # A run on the congas brings the loop round again.
            for k, step in enumerate((8, 9, 10, 11, 12, 13, 14, 15)):
                loop.put(bar, step, kit.conga_hi if k % 3 != 2 else kit.conga_lo, 0.4 + 0.06 * k)
            loop.put(bar, 3, kit.conga_hi, 0.6)
            loop.put(bar, 6, kit.conga_lo, 0.6)
        else:
            for step in (3, 11, 14):
                loop.put(bar, step, kit.conga_hi, 0.6)
            for step in (6, 15):
                loop.put(bar, step, kit.conga_lo, 0.62)
            if bar % 4 == 3:
                for step in (12, 13):
                    loop.put(bar, step, kit.conga_lo, 0.5)


def dark_bed():
    loop = Loop(11)
    kit = Kit(loop.rng)
    for bar, chord in enumerate(DARK_CHORDS):
        for name in DARK_PAD[chord]:
            loop.put(bar, 0, pad(hz(name), 16 * STEP / SR + 0.7, attack=0.6, release=0.9), 0.2, loose=0)
        for step, name in BED_KALIMBA[bar]:
            loop.put(bar, step, kalimba(hz(name)), 0.55)
        loop.put(bar, 0, kit.heart, 0.75, loose=0.001)
        loop.put(bar, 10, kit.heart, 0.45, loose=0.001)
    return loop.done(wet=0.38, room=0.84)


def dark_perc():
    loop = Loop(12)
    _percussion(loop, Kit(loop.rng))
    return loop.done(wet=0.1, room=0.6)


def dark_bass():
    loop = Loop(13)
    for bar, chord in enumerate(DARK_CHORDS):
        for step, name, steps in DARK_BASS[chord]:
            loop.put(bar, step, bass(hz(name), steps * STEP / SR * 0.92), 0.9, loose=0.002)
    return lp1(loop.done(), SR, 2600, wrap=True)


def dark_guitar():
    loop = Loop(14)
    for bar, chord in enumerate(DARK_CHORDS):
        for step, name in DARK_GUITAR[chord]:
            loop.put(bar, step, guitar(hz(name), 0.34), 0.8 if step % 4 == 0 else 0.62)
        for step in (2, 7, 10, 15):
            for k, name in enumerate(DARK_CHANK[chord]):
                loop.put(bar, step, guitar(hz(name), 0.09, muted=True), 0.3, loose=0.004 + 0.002 * k)
    return loop.done(wet=0.16, room=0.7)


def dark_boss():
    """Tension for the boss: low stabs, a nervous string figure, a shiver
    high up, and rolling toms."""
    loop = Loop(15)
    kit = Kit(loop.rng)
    for bar, chord in enumerate(DARK_CHORDS):
        root = hz(BOSS_ROOT[chord])
        for step in (0, 3, 6, 11):
            n = 0.2
            stab = [0.0] * int(SR * n)
            for detune in (0.994, 1.0, 1.007):
                mix(stab, tone(SR, n, root * detune, shape='saw'), gain=0.4)
                mix(stab, tone(SR, n, root * 2 * detune, shape='saw'), gain=0.25)
            stab = sat(lp1(lp1(stab, SR, 1500), SR, 1500), 2.5)
            loop.put(bar, step, decay(stab, SR, 0.22, attack=0.004, hold=0.05), 0.75 if step == 0 else 0.55,
                     loose=0.001)
        for k, name in enumerate(BOSS_OSTINATO[chord] * 2):
            note = partials(SR, hz(name), 0.11, [(h, 1.0 / h, 0.12) for h in range(1, 9)], attack=0.004)
            loop.put(bar, k, sat(note, 2.0), 0.34 if k % 4 == 0 else 0.24, loose=0.002)
        # Two notes a semitone apart, trembling.
        n = 16 * STEP / SR
        for name in ('E5', 'F5'):
            shiver = pad(hz(name), n + 0.2, attack=0.3, release=0.3)
            for i in range(len(shiver)):
                shiver[i] *= 0.7 + 0.3 * math.sin(TAU * 7.0 * i / SR)
            loop.put(bar, 0, lp1(shiver, SR, 3000), 0.1, loose=0)
        if bar % 2 == 1:
            for k, step in enumerate((10, 11, 12, 13, 14, 15)):
                loop.put(bar, step, kit.tom, 0.4 + 0.08 * k, loose=0.001)
        loop.put(bar, 0, kit.tom, 0.7, loose=0.001)
        loop.put(bar, 8, kit.tom, 0.5, loose=0.001)
    return loop.done(wet=0.2, room=0.8)


def bright_mix():
    """Highlife in A major: light is back."""
    perc = Loop(21)
    kit = Kit(perc.rng)
    _percussion(perc, kit, bright=True)
    drums = perc.done(wet=0.1, room=0.6)

    low = Loop(22)
    for bar, chord in enumerate(BRIGHT_CHORDS):
        for step, name, steps in BRIGHT_BASS[chord[0]]:
            low.put(bar, step, bass(hz(name), steps * STEP / SR * 0.9), 0.9, loose=0.002)
    bass_line = lp1(low.done(), SR, 2600, wrap=True)

    strings = Loop(23)
    for bar, chord in enumerate(BRIGHT_CHORDS):
        for note in BRIGHT_GUITAR[chord]:
            step = note[0]
            for k, name in enumerate(note[1:]):
                strings.put(bar, step, guitar(hz(name), 0.36), (0.8 if step % 4 == 0 else 0.64) * (1.0 - 0.2 * k),
                            loose=0.003 + 0.002 * k)
        for step in (2, 6, 10, 14):
            for k, name in enumerate(BRIGHT_SKANK[chord[0]]):
                strings.put(bar, step, guitar(hz(name), 0.1, muted=True), 0.3, loose=0.003 + 0.002 * k)
    guitars = strings.done(wet=0.16, room=0.7)

    bars = Loop(24)
    for bar, notes in enumerate(BRIGHT_MARIMBA):
        for step, name in notes:
            bars.put(bar, step, marimba(hz(name)), 0.7)
    tune = bars.done(wet=0.3, room=0.8)

    out = [0.0] * LENGTH
    mix(out, drums, gain=0.95)
    mix(out, bass_line, gain=1.0)
    mix(out, guitars, gain=0.75)
    mix(out, tune, gain=0.5)
    return out


LAYERS = {
    'music_bed': dark_bed,
    'music_perc': dark_perc,
    'music_bass': dark_bass,
    'music_guitar': dark_guitar,
    'music_boss': dark_boss,
    'music_bright': bright_mix,
}
