"""Every sound effect of UP NEPA!, made from arithmetic (see tool/synth.py).

Each function returns one sound as a list of floats. Nothing is sampled or
copied from anywhere.
"""

import math

from synth import (TAU, biquad, decay, echo, fade_in, fade_out, hp1, lp1, mix, noise, partials, reverb, sat, shape,
                   silence, swell, sweep, tone)

# ── The torch and the enemies ───────────────────────────────────────────────


def bolt(sr, rng, variant=0):
    """A soft 'pew' that stays pleasant five times a second: a falling sine
    with a breath of filtered noise, no hard edge."""
    f = (1180.0, 1320.0, 1050.0)[variant]
    x = tone(sr, 0.12, f, f * 0.42, 'sine')
    mix(x, tone(sr, 0.12, f * 2.0, f * 0.84, 'tri'), gain=0.16)
    decay(x, sr, 0.11, attack=0.005)
    puff = decay(lp1(noise(len(x), rng), sr, 2400), sr, 0.035, attack=0.003)
    mix(x, puff, gain=0.22)
    return lp1(x, sr, 4500)


def hit(sr, rng):
    x = decay(biquad(noise(int(sr * 0.09), rng), sr, 'bp', 1700, 1.2), sr, 0.05, attack=0.001)
    mix(x, decay(tone(sr, 0.09, 430, 170, 'sine'), sr, 0.07, attack=0.001), gain=0.9)
    return x


def kill(sr, rng, variant=0):
    """A round pop: a quick upward 'bloop', a snap, and a tiny chime."""
    base = (400.0, 475.0, 535.0, 600.0)[variant]
    x = silence(sr, 0.3)
    mix(x, decay(tone(sr, 0.16, base, base * 2.5, 'sine'), sr, 0.13, attack=0.002))
    mix(x, decay(hp1(noise(int(sr * 0.04), rng), sr, 2500), sr, 0.022, attack=0.0005), gain=0.5)
    mix(x, decay(tone(sr, 0.1, base * 0.5, base * 0.3, 'sine'), sr, 0.08, attack=0.002), gain=0.6)
    mix(x, partials(sr, base * 4.0, 0.2, [(1, 0.5, 0.14), (1.5, 0.3, 0.1)]), at=int(sr * 0.035), gain=0.35)
    return fade_out(x, sr, 0.03)


def split(sr, rng):
    x = silence(sr, 0.2)
    mix(x, decay(tone(sr, 0.08, 520, 250, 'sine'), sr, 0.07, attack=0.003))
    mix(x, decay(tone(sr, 0.09, 680, 330, 'sine'), sr, 0.08, attack=0.003), at=int(sr * 0.08))
    return lp1(sat(x, 1.5), sr, 3000)


def dash(sr, rng):
    """The wire snake strikes: a rising hiss with an electric buzz under it."""
    n = int(sr * 0.42)
    hiss = sweep(noise(n, rng), sr, 700, 5200, q=3.0)
    shape(hiss, [(0, 0), (0.12, 0.5), (0.7, 1.0), (1.0, 0.0)])
    buzz = tone(sr, 0.42, 110, 260, 'saw')
    for i in range(n):
        buzz[i] *= 0.5 + 0.5 * math.sin(TAU * 50.0 * i / sr)
    buzz = lp1(buzz, sr, 1800)
    shape(buzz, [(0, 0), (0.1, 1.0), (0.6, 0.7), (1.0, 0.0)])
    mix(hiss, buzz, gain=0.35)
    return hiss


def mosquito(sr, rng):
    """A thin whine that loops: every wobble fits the loop a whole number of
    times, so the end meets the start."""
    seconds = 2.0
    n = int(sr * seconds)
    out = [0.0] * n
    for i in range(n):
        t = i / sr
        ph = TAU * 610.0 * t + 5.0 * math.sin(TAU * 3.0 * t) + 9.0 * math.sin(TAU * 0.5 * t)
        v = 0.0
        for k in (1, 2, 3, 4, 5):
            v += math.sin(k * ph) / k
        out[i] = v * (0.62 + 0.28 * math.sin(TAU * 1.5 * t) + 0.1 * math.sin(TAU * 23.0 * t))
    return biquad(out, sr, 'bp', 1300, 0.9, wrap=True)


# ── Things picked up ────────────────────────────────────────────────────────

# Steps up a five-note scale: quick pickups climb it.
PICKUP_STEPS = (0, 2, 4, 7, 9, 12, 14, 16)


def pickup(sr, rng, step=0):
    f = 880.0 * 2.0 ** (PICKUP_STEPS[step] / 12.0)
    x = silence(sr, 0.2)
    mix(x, partials(sr, f, 0.09, [(1, 1.0, 0.12), (2, 0.3, 0.08), (3, 0.14, 0.05)]))
    mix(x, partials(sr, f * 1.5, 0.15, [(1, 1.0, 0.17), (2, 0.28, 0.1), (4, 0.08, 0.05)]), at=int(sr * 0.045))
    return x


def battery(sr, rng):
    """Charging up: four quick rising notes and a little electric zip."""
    x = silence(sr, 0.55)
    for k, f in enumerate((659.3, 880.0, 1108.7, 1318.5)):
        note = partials(sr, f, 0.2, [(1, 1.0, 0.2), (2, 0.4, 0.12), (3, 0.25, 0.08), (5, 0.1, 0.04)])
        mix(x, note, at=int(sr * 0.055 * k), gain=0.7 + 0.1 * k)
    zip_ = sweep(tone(sr, 0.3, 180, 1500, 'saw'), sr, 400, 3500, q=2.5)
    shape(zip_, [(0, 0), (0.2, 0.6), (0.85, 1.0), (1.0, 0)])
    mix(x, zip_, gain=0.3)
    return fade_out(x, sr, 0.05)


def fuel(sr, rng):
    """Glug, glug, glug, and a friendly low note."""
    x = silence(sr, 0.6)
    for k, (f, at) in enumerate(((175.0, 0.0), (150.0, 0.12), (205.0, 0.23))):
        glug = decay(tone(sr, 0.11, f, f * 1.9, 'sine'), sr, 0.09, attack=0.006)
        mix(x, glug, at=int(sr * at), gain=1.0 - 0.1 * k)
    slosh = lp1(noise(int(sr * 0.4), rng), sr, 900)
    shape(slosh, [(0, 0), (0.2, 1.0), (0.6, 0.5), (1.0, 0)])
    mix(x, slosh, gain=0.25)
    mix(x, partials(sr, 220.0, 0.25, [(1, 1.0, 0.3), (3.93, 0.3, 0.1)]), at=int(sr * 0.33), gain=0.6)
    return fade_out(x, sr, 0.04)


def heal(sr, rng):
    x = silence(sr, 0.55)
    for k, f in enumerate((440.0, 554.4, 659.3, 880.0)):
        note = partials(sr, f, 0.4, [(1, 1.0, 0.45), (2, 0.2, 0.25), (5.4, 0.15, 0.1)], attack=0.004)
        mix(x, note, at=int(sr * 0.07 * k), gain=0.8)
    return fade_out(reverb(x, sr, wet=0.3, room=0.8, tail=0.25), sr, 0.1)


def upgrade(sr, rng):
    """A bright climbing chime that ends on a held chord."""
    x = silence(sr, 0.75)
    for k, f in enumerate((659.3, 830.6, 987.8, 1318.5)):
        note = partials(sr, f, 0.5, [(1, 1.0, 0.5), (2, 0.35, 0.3), (3, 0.2, 0.2), (4.1, 0.1, 0.1)], attack=0.003)
        mix(x, note, at=int(sr * 0.065 * k), gain=0.75)
    for k, f in enumerate((2637.0, 3322.4, 3951.1, 5274.0)):
        mix(x, partials(sr, f, 0.12, [(1, 1.0, 0.1)]), at=int(sr * (0.28 + 0.04 * k)), gain=0.14)
    return fade_out(reverb(x, sr, wet=0.3, room=0.82, tail=0.3), sr, 0.12)


# ── The generator ───────────────────────────────────────────────────────────

def _putt(sr, rng, level=1.0):
    """One firing of a small petrol engine."""
    x = partials(sr, 84.0, 0.06, [(1, 1.0, 0.06), (2, 0.7, 0.05), (3.1, 0.4, 0.035), (5.2, 0.2, 0.02)], attack=0.001)
    mix(x, decay(lp1(noise(len(x), rng), sr, 1400), sr, 0.03, attack=0.001), gain=0.5)
    return [v * level for v in x]


def gen_start(sr, rng):
    """Two pulls on the cord, then the engine catches and speeds up."""
    x = silence(sr, 1.5)
    for at in (0.0, 0.3):
        n = int(sr * 0.2)
        pull = biquad(noise(n, rng), sr, 'bp', 1300, 1.5)
        for i in range(n):
            pull[i] *= 0.5 + 0.5 * math.sin(TAU * (40.0 + 60.0 * i / n) * i / sr)
        shape(pull, [(0, 0), (0.15, 1.0), (0.8, 0.7), (1.0, 0)])
        mix(x, pull, at=int(sr * at), gain=0.5)
    t = 0.56
    rate = 7.0
    k = 0
    while t < 1.46:
        mix(x, _putt(sr, rng, min(1.0, 0.45 + 0.07 * k)), at=int(sr * t))
        t += 1.0 / rate
        rate = min(28.0, rate * 1.17)
        k += 1
    return fade_out(sat(x, 1.3), sr, 0.03)


def gen_loop(sr, rng):
    """The running hum: 28 firings a second, a low drone and a rattle."""
    seconds = 2.0
    n = int(sr * seconds)
    x = [0.0] * n
    fires = 56
    for k in range(fires):
        mix(x, _putt(sr, rng, 1.0 if k % 2 == 0 else 0.78), at=k * n // fires, wrap=True)
    rattle = biquad(noise(n, rng), sr, 'bp', 2400, 1.2, wrap=True)
    for i in range(n):
        t = i / sr
        x[i] += 0.3 * math.sin(TAU * 56.0 * t) + 0.16 * math.sin(TAU * 112.0 * t + 0.6)
        x[i] += rattle[i] * 0.1 * (0.5 + 0.5 * math.sin(TAU * 28.0 * t))
        x[i] *= 1.0 + 0.07 * math.sin(TAU * 1.0 * t) + 0.04 * math.sin(TAU * 2.5 * t)
    return sat(x, 1.2)


def gen_stop(sr, rng):
    x = silence(sr, 1.15)
    t = 0.0
    rate = 27.0
    k = 0
    while t < 0.85:
        mix(x, _putt(sr, rng, max(0.2, 1.0 - 0.05 * k)), at=int(sr * t))
        t += 1.0 / rate
        rate = max(4.5, rate * 0.86)
        k += 1
    cough = decay(lp1(noise(int(sr * 0.2), rng), sr, 700), sr, 0.15, attack=0.01)
    mix(x, cough, at=int(sr * 0.9), gain=0.5)
    mix(x, partials(sr, 2100.0, 0.1, [(1, 1.0, 0.08), (2.6, 0.4, 0.04)]), at=int(sr * 1.0), gain=0.12)
    return fade_out(sat(x, 1.3), sr, 0.03)


# ── The player ──────────────────────────────────────────────────────────────

def hurt(sr, rng):
    """Being hit: a falling 'oof' with a thump, more cartoon than pain."""
    n = int(sr * 0.34)
    voice = sweep(tone(sr, 0.34, 340, 115, 'saw'), sr, 1500, 380, q=1.6, kind='lp')
    decay(voice, sr, 0.26, attack=0.004)
    x = [0.0] * n
    mix(x, voice, gain=0.7)
    mix(x, decay(tone(sr, 0.16, 170, 58, 'sine'), sr, 0.13, attack=0.001))
    mix(x, decay(hp1(noise(int(sr * 0.05), rng), sr, 900), sr, 0.03, attack=0.0005), gain=0.45)
    return fade_out(sat(x, 1.8), sr, 0.02)


def block(sr, rng):
    """A hit that did no harm: a clean metal 'tink'."""
    x = partials(sr, 1850.0, 0.3, [(1, 1.0, 0.26), (2.76, 0.55, 0.18), (5.4, 0.3, 0.1)], attack=0.0005)
    mix(x, decay(hp1(noise(int(sr * 0.01), rng), sr, 3000), sr, 0.006, attack=0.0003), gain=0.4)
    mix(x, decay(tone(sr, 0.06, 300, 180, 'sine'), sr, 0.05, attack=0.001), gain=0.4)
    return x


def warn(sr, rng):
    """A wooden 'tk-tok' when an attack is on its way."""
    x = silence(sr, 0.14)
    mix(x, partials(sr, 1568.0, 0.06, [(1, 1.0, 0.05), (2.4, 0.3, 0.025)], attack=0.0008))
    mix(x, partials(sr, 1174.7, 0.07, [(1, 1.0, 0.06), (2.4, 0.3, 0.03)], attack=0.0008), at=int(sr * 0.065))
    return x


def click(sr, rng):
    x = partials(sr, 1100.0, 0.05, [(1, 1.0, 0.035), (2.7, 0.4, 0.015)], attack=0.0005)
    mix(x, decay(hp1(noise(int(sr * 0.008), rng), sr, 2000), sr, 0.005, attack=0.0003), gain=0.3)
    return x


# ── The boss ────────────────────────────────────────────────────────────────

def _growl(sr, rng, seconds, f=50.0):
    """Mains hum gone wrong: detuned saws, overdriven, throbbing at 50 Hz."""
    n = int(sr * seconds)
    x = [0.0] * n
    for detune, level in ((0.993, 0.4), (1.0, 0.5), (1.011, 0.4), (2.004, 0.25), (3.01, 0.12)):
        mix(x, tone(sr, seconds, f * detune, shape='saw'), gain=level)
    for i in range(n):
        t = i / sr
        x[i] *= 0.6 + 0.4 * math.sin(TAU * 100.0 * t) * math.sin(TAU * 6.5 * t)
    x = sweep(sat(x, 3.0), sr, 500, 1700, q=1.2, kind='lp')
    crackle = [0.0] * n
    for _ in range(int(seconds * 45)):
        at = rng.randrange(n - 40)
        level = rng.uniform(0.3, 1.0) * rng.choice((-1, 1))
        for j in range(rng.randrange(4, 30)):
            crackle[at + j] += level * rng.uniform(0.3, 1.0)
    mix(x, hp1(crackle, sr, 1500), gain=0.28)
    return x


def boss_arrive(sr, rng):
    """A very heavy thing lands, then growls with electricity."""
    x = silence(sr, 2.3)
    mix(x, sat(decay(tone(sr, 0.7, 98, 31, 'sine'), sr, 0.6, attack=0.005), 2.2))
    crash = lp1(noise(int(sr * 0.7), rng), sr, 1700)
    mix(x, decay(crash, sr, 0.5, attack=0.005), gain=0.55)
    mix(x, partials(sr, 163.0, 0.8, [(1, 1.0, 0.7), (2.32, 0.5, 0.45), (3.87, 0.3, 0.3), (5.9, 0.2, 0.2)], attack=0.005), gain=0.3)
    for _ in range(9):
        at = rng.uniform(0.12, 0.6)
        tick = decay(biquad(noise(int(sr * 0.03), rng), sr, 'bp', rng.uniform(900, 2600), 3.0), sr, 0.02)
        mix(x, tick, at=int(sr * at), gain=rng.uniform(0.1, 0.25))
    growl = _growl(sr, rng, 1.9)
    shape(growl, [(0, 0), (0.25, 0.6), (0.55, 1.0), (0.8, 0.5), (1.0, 0)])
    mix(x, growl, at=int(sr * 0.3), gain=0.55)
    return fade_out(reverb(x, sr, wet=0.22, room=0.82), sr, 0.15)


def boss_slam(sr, rng):
    x = silence(sr, 0.95)
    mix(x, sat(decay(tone(sr, 0.6, 125, 34, 'sine'), sr, 0.45, attack=0.004), 2.5))
    mix(x, decay(lp1(noise(int(sr * 0.5), rng), sr, 2400), sr, 0.34, attack=0.004), gain=0.5)
    mix(x, partials(sr, 178.0, 0.6, [(1, 1.0, 0.5), (2.3, 0.5, 0.3), (3.9, 0.3, 0.2)]), gain=0.3)
    for _ in range(6):
        tick = decay(biquad(noise(int(sr * 0.03), rng), sr, 'bp', rng.uniform(800, 2200), 3.0), sr, 0.02)
        mix(x, tick, at=int(sr * rng.uniform(0.1, 0.5)), gain=rng.uniform(0.08, 0.2))
    return fade_out(reverb(x, sr, wet=0.18, room=0.78), sr, 0.1)


def boss_spark(sr, rng):
    """A crackling zap."""
    n = int(sr * 0.32)
    x = sweep(noise(n, rng), sr, 6000, 900, q=4.0)
    for i in range(n):
        x[i] *= 0.45 + 0.55 * (1.0 if math.sin(TAU * 110.0 * i / sr) > 0 else 0.25)
    decay(x, sr, 0.24, attack=0.001)
    mix(x, decay(lp1(tone(sr, 0.16, 1700, 280, 'saw'), sr, 3000), sr, 0.12, attack=0.001), gain=0.3)
    return fade_out(x, sr, 0.02)


def boss_summon(sr, rng):
    """An eerie rising call."""
    n = int(sr * 0.9)
    x = tone(sr, 0.9, 175, 700, 'sine', vib=0.035, vib_hz=9.0)
    low = lp1(tone(sr, 0.9, 87.5, 350, 'saw', vib=0.035, vib_hz=9.0), sr, 900)
    mix(x, low, gain=0.5)
    for i in range(n):
        x[i] *= 0.7 + 0.3 * math.sin(TAU * 14.0 * i / sr)
    shape(x, [(0, 0), (0.15, 0.6), (0.75, 1.0), (1.0, 0)])
    return fade_out(reverb(sat(x, 1.5), sr, wet=0.35, room=0.84, tail=0.25), sr, 0.12)


def boss_dead(sr, rng):
    """The Transformer winds down, pops, and gives one last bright ring."""
    x = silence(sr, 2.7)
    n = int(sr * 1.7)
    whine = tone(sr, 1.7, 230, 28, 'saw')
    for i in range(n):
        whine[i] *= 0.65 + 0.35 * math.sin(TAU * 50.0 * i / sr)
    whine = sweep(sat(whine, 2.5), sr, 3200, 220, q=1.3, kind='lp')
    shape(whine, [(0, 0), (0.03, 1.0), (0.7, 0.8), (1.0, 0)])
    mix(x, whine, gain=0.6)
    for k, at in enumerate((0.08, 0.42, 0.78, 1.08, 1.32)):
        pop = decay(tone(sr, 0.25, 210 - 20 * k, 55, 'sine'), sr, 0.2, attack=0.001)
        mix(pop, decay(lp1(noise(len(pop), rng), sr, 2600), sr, 0.12, attack=0.0005), gain=0.7)
        mix(x, sat(pop, 2.0), at=int(sr * at), gain=0.5 + 0.06 * k)
    mix(x, sat(decay(tone(sr, 0.7, 110, 30, 'sine'), sr, 0.55, attack=0.001), 2.5), at=int(sr * 1.68), gain=0.9)
    mix(x, decay(lp1(noise(int(sr * 0.5), rng), sr, 2000), sr, 0.4, attack=0.001), at=int(sr * 1.68), gain=0.45)
    for f in (440.0, 554.4, 659.3, 880.0):
        ring = partials(sr, f, 0.9, [(1, 1.0, 0.9), (2, 0.3, 0.5), (3, 0.15, 0.3)], attack=0.004)
        mix(x, ring, at=int(sr * 1.74), gain=0.16)
    return fade_out(reverb(x, sr, wet=0.25, room=0.84), sr, 0.2)


# ── UP NEPA! ────────────────────────────────────────────────────────────────

def meter_full(sr, rng):
    """The meter trips: one small relay 'clunk'. It has to be short, because
    after it comes half a second of true silence."""
    x = partials(sr, 140.0, 0.09, [(1, 1.0, 0.06), (2.6, 0.5, 0.035), (17.0, 0.25, 0.012)], attack=0.0005)
    mix(x, decay(hp1(noise(int(sr * 0.006), rng), sr, 2500), sr, 0.004, attack=0.0003), gain=0.5)
    return x


def flicker(sr, rng):
    """Bulbs catching: starter 'tinks', then the tubes hum up."""
    x = silence(sr, 0.8)
    for at in (0.0, 0.085, 0.15, 0.29):
        f = rng.uniform(3000.0, 3700.0)
        tink = partials(sr, f, 0.07, [(1, 1.0, 0.06), (1.48, 0.5, 0.045), (2.2, 0.3, 0.025)], attack=0.0005)
        mix(x, tink, at=int(sr * at), gain=rng.uniform(0.5, 0.8))
    n = int(sr * 0.6)
    hum = [0.0] * n
    for i in range(n):
        t = i / sr
        hum[i] = 0.6 * math.sin(TAU * 100.0 * t) + 0.3 * math.sin(TAU * 200.0 * t) + 0.2 * math.sin(TAU * 300.0 * t)
    shape(hum, [(0, 0), (0.35, 1.0), (0.6, 0.6), (1.0, 0)])
    mix(x, hum, at=int(sr * 0.18), gain=0.5)
    air = hp1(noise(n, rng), sr, 5000)
    shape(air, [(0, 0), (0.3, 1.0), (1.0, 0)])
    mix(x, air, at=int(sr * 0.18), gain=0.12)
    return fade_out(x, sr, 0.05)


# Vowel sounds as three resonances each (frequency, sharpness, level).
_VOWELS = {
    'up': ((640, 6, 1.0), (1190, 8, 0.55), (2390, 9, 0.2)),
    'ne': ((530, 6, 1.0), (1840, 9, 0.6), (2480, 9, 0.3)),
    'pa': ((760, 5, 1.0), (1150, 7, 0.65), (2500, 9, 0.25)),
    'ye': ((480, 6, 1.0), (2000, 9, 0.5), (2600, 9, 0.25)),
}


def _voice(sr, vowel, seconds, f0, f1, size, attack, release, rng):
    """One person holding one vowel: a buzzing source through three
    resonances. size scales the resonances (smaller people sound brighter)."""
    src = tone(sr, seconds, f0, f1, 'saw', vib=rng.uniform(0.008, 0.02), vib_hz=rng.uniform(4.5, 6.5),
               phase=rng.random())
    breath = noise(len(src), rng)
    for i in range(len(src)):
        src[i] += breath[i] * 0.12
    out = [0.0] * len(src)
    for f, q, level in _VOWELS[vowel]:
        mix(out, biquad(src, sr, 'bp', f * size, q), gain=level)
    return swell(out, sr, attack, release)


def up_nepa(sr, rng):
    """PLACEHOLDER for the owner's own recording. A made-up crowd shouts three
    syllables ('UP - NE - PA!'), then cheers, over a rising major chord."""
    total = 2.7
    crowd = silence(sr, total)
    for v in range(18):
        kind = v % 3  # men, women, children
        f0 = (rng.uniform(105, 160), rng.uniform(190, 260), rng.uniform(280, 380))[kind]
        size = (1.0, 1.14, 1.28)[kind]
        late = rng.uniform(0.0, 0.05)
        level = rng.uniform(0.6, 1.0)
        mix(crowd, _voice(sr, 'up', rng.uniform(0.15, 0.19), f0, f0 * 1.03, size, 0.02, 0.05, rng),
            at=int(sr * late), gain=level)
        mix(crowd, _voice(sr, 'ne', rng.uniform(0.2, 0.25), f0 * 1.12, f0 * 1.16, size, 0.03, 0.06, rng),
            at=int(sr * (0.25 + late)), gain=level)
        mix(crowd, _voice(sr, 'pa', rng.uniform(0.85, 1.2), f0 * 1.33, f0 * rng.uniform(1.42, 1.6), size, 0.03, 0.5,
                          rng), at=int(sr * (0.53 + late)), gain=level * 1.1)
    # The 'p' of UP and of PA: two soft bursts of air.
    for at in (0.17, 0.5):
        puff = decay(biquad(noise(int(sr * 0.05), rng), sr, 'bp', 1400, 0.8), sr, 0.03, attack=0.002)
        mix(crowd, puff, at=int(sr * at), gain=1.2)
    # The cheer afterwards: many people on 'yeee' and 'aaah', drifting.
    for v in range(14):
        f0 = rng.uniform(150, 420)
        size = 1.0 if f0 < 180 else (1.14 if f0 < 280 else 1.28)
        start = rng.uniform(1.0, 1.45)
        long = rng.uniform(0.8, total - start - 0.02)
        vowel = 'ye' if v % 2 else 'pa'
        mix(crowd, _voice(sr, vowel, long, f0 * 1.3, f0 * rng.uniform(1.1, 1.5), size, 0.12, 0.45, rng),
            at=int(sr * start), gain=rng.uniform(0.3, 0.55))
    # Clapping and a whistle.
    claps = silence(sr, total)
    for _ in range(70):
        at = rng.uniform(1.0, total - 0.25)
        clap = decay(biquad(noise(int(sr * 0.03), rng), sr, 'bp', rng.uniform(1100, 2300), 1.3), sr, 0.018)
        mix(claps, clap, at=int(sr * at), gain=rng.uniform(0.3, 0.9))
    whistle = tone(sr, 0.5, 2300, 3300, 'sine', vib=0.01, vib_hz=11)
    mix(claps, swell(whistle, sr, 0.06, 0.2), at=int(sr * 1.25), gain=0.22)
    shape(claps, [(0, 1.0), (0.75, 1.0), (1.0, 0.0)])
    # The rising chord: A major climbing, one note after another, then held.
    chord = silence(sr, total)
    for k, f in enumerate((220.0, 277.2, 329.6, 440.0, 554.4, 659.3, 880.0)):
        at = 0.53 + 0.07 * k
        long = total - at - 0.05
        note = [0.0] * int(sr * long)
        for detune in (0.997, 1.003):
            mix(note, tone(sr, long, f * detune, shape='saw'), gain=0.4)
        note = lp1(lp1(note, sr, 2200), sr, 2200)
        shape(note, [(0, 0), (0.04, 1.0), (0.5, 0.7), (1.0, 0)])
        mix(chord, note, at=int(sr * at), gain=0.5)
    out = silence(sr, total)
    mix(out, sat([v * 0.35 for v in crowd], 1.2), gain=0.45)
    mix(out, claps, gain=0.26)
    mix(out, chord, gain=0.17)
    out = reverb(out, sr, wet=0.22, room=0.8)
    return fade_out(fade_in(out, sr, 0.004), sr, 0.45)


def lights_out(sr, rng):
    """The light goes again: a soft sagging 'bwooom'."""
    n = int(sr * 0.7)
    x = lp1(tone(sr, 0.7, 300, 62, 'tri'), sr, 1200)
    for i in range(n):
        x[i] *= 0.75 + 0.25 * math.sin(TAU * 50.0 * i / sr)
    shape(x, [(0, 0), (0.05, 1.0), (0.5, 0.6), (1.0, 0)])
    return x


def game_over(sr, rng):
    """Comic, not sad: three cheeky 'wah's stepping down, a long slide off
    the end, and a spring 'boing'."""
    x = silence(sr, 1.9)
    notes = ((329.6, 0.0, 0.2), (293.7, 0.24, 0.2), (246.9, 0.48, 0.2))
    for f, at, long in notes:
        wah = sweep(tone(sr, long, f, f * 0.97, 'saw', vib=0.01, vib_hz=6), sr, 450, 1500, q=2.2, kind='lp')
        shape(wah, [(0, 0), (0.12, 1.0), (0.7, 0.8), (1.0, 0)])
        mix(x, wah, at=int(sr * at), gain=0.7)
    slide = sweep(tone(sr, 0.75, 220, 98, 'saw', vib=0.03, vib_hz=7), sr, 1500, 380, q=2.2, kind='lp')
    shape(slide, [(0, 0), (0.05, 1.0), (0.6, 0.8), (1.0, 0)])
    mix(x, slide, at=int(sr * 0.72), gain=0.8)
    n = int(sr * 0.4)
    boing = [0.0] * n
    for i in range(n):
        t = i / sr
        boing[i] = math.sin(TAU * 150.0 * t + 9.0 * math.exp(-t * 6.0) * math.sin(TAU * 21.0 * t))
    decay(boing, sr, 0.35, attack=0.003)
    mix(x, boing, at=int(sr * 1.48), gain=0.6)
    return fade_out(echo(sat(x, 1.4), sr, 0.11, feedback=0.2, level=0.15), sr, 0.05)


# ── The night ───────────────────────────────────────────────────────────────

def crickets(sr, rng):
    """Night in the compound, as a loop: two near crickets, a far trill, a
    frog now and then, and a little moving air."""
    seconds = 8.0
    n = int(sr * seconds)
    x = [0.0] * n

    def pulse(freq, long):
        m = int(sr * long)
        f = freq * rng.uniform(0.992, 1.008)
        return [math.sin(TAU * f * i / sr) * (0.5 - 0.5 * math.cos(TAU * i / m)) for i in range(m)]

    for k in range(16):  # near cricket: three quick pulses twice a second
        for p in range(3):
            mix(x, pulse(4300.0, 0.02), at=int(sr * (0.5 * k + 0.031 * p)), gain=0.9, wrap=True)
    for k in range(10):  # second cricket, a little higher and slower
        for p in range(4):
            mix(x, pulse(4760.0, 0.018), at=int(sr * (0.8 * k + 0.23 + 0.027 * p)), gain=0.55, wrap=True)
    far = [0.0] * n
    for cycle in range(2):  # far away: a long trill, then rest
        for p in range(40):
            mix(far, pulse(3900.0, 0.026), at=int(sr * (4.0 * cycle + 1.1 + 0.04 * p)), gain=0.3, wrap=True)
    mix(x, lp1(far, sr, 3500, wrap=True))
    for at in (2.9, 3.12, 6.4):  # frog
        m = int(sr * 0.11)
        croak = [math.sin(TAU * 310.0 * i / sr) * (0.5 + 0.5 * math.sin(TAU * 42.0 * i / sr)) *
                 (0.5 - 0.5 * math.cos(TAU * i / m)) for i in range(m)]
        mix(x, croak, at=int(sr * at), gain=0.3, wrap=True)
    air = lp1(noise(n, rng), sr, 420, wrap=True)
    for i in range(n):
        x[i] += air[i] * 0.25 * (1.0 + 0.4 * math.sin(TAU * 0.25 * i / sr))
    return reverb(x, sr, wet=0.18, room=0.7, wrap=True)
