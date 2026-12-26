"""Small sound-making toolbox for tool/make_audio.py.

Standard library only. A sound is a plain list of floats (one channel);
+1.0 and -1.0 are full scale. Nothing here reads a sample from anywhere:
every sound starts as arithmetic.
"""

import math

TAU = 2.0 * math.pi

_NOTE = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def hz(name):
    """'A4' -> 440.0, 'C#5', 'Bb2' ..."""
    step = _NOTE[name[0]]
    rest = name[1:]
    while rest[0] in '#b':
        step += 1 if rest[0] == '#' else -1
        rest = rest[1:]
    midi = 12 * (int(rest) + 1) + step
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def silence(sr, seconds):
    return [0.0] * int(sr * seconds)


def mix(dst, src, at=0, gain=1.0, wrap=False):
    """Add src into dst starting at sample `at`. With wrap, what runs past
    the end comes back in at the start (for loops)."""
    n = len(dst)
    if wrap:
        at %= n
        m = min(len(src), n - at)
        for i in range(m):
            dst[at + i] += src[i] * gain
        j = 0
        for i in range(m, len(src)):
            dst[j] += src[i] * gain
            j += 1
            if j >= n:
                j = 0
    else:
        if at < 0:
            src = src[-at:]
            at = 0
        m = min(len(src), n - at)
        for i in range(m):
            dst[at + i] += src[i] * gain
    return dst


def gain(x, g):
    return [v * g for v in x]


def noise(n, rng):
    u = rng.uniform
    return [u(-1.0, 1.0) for _ in range(n)]


def partials(sr, freq, seconds, parts, attack=0.002):
    """A struck or plucked tone: a sum of sine partials that each ring out.
    parts = [(ratio, level, t60 seconds), ...]. Exactly in tune and never
    aliased (partials above the band are left out)."""
    n = int(sr * seconds)
    buf = [0.0] * n
    for ratio, amp, t60 in parts:
        f = freq * ratio
        if f >= sr * 0.46:
            continue
        w = TAU * f / sr
        c = 2.0 * math.cos(w)
        d = 10.0 ** (-3.0 / (t60 * sr))
        s1 = 0.0
        s2 = -math.sin(w)
        e = amp
        for i in range(n):
            s = c * s1 - s2
            s2 = s1
            s1 = s
            buf[i] += s * e
            e *= d
    a = max(1, int(attack * sr))
    for i in range(min(a, n)):
        buf[i] *= i / a
    fade_out(buf, sr, 0.004)
    return buf


def tone(sr, seconds, f0, f1=None, shape='sine', phase=0.0, vib=0.0, vib_hz=5.0):
    """An oscillator whose pitch glides from f0 to f1 (evenly in pitch).
    Shapes: sine, tri, saw, square, pulse (narrow)."""
    n = int(sr * seconds)
    f1 = f0 if f1 is None else f1
    r = (f1 / f0) ** (1.0 / max(1, n))
    f = f0
    ph = phase
    out = [0.0] * n
    vw = TAU * vib_hz / sr
    for i in range(n):
        ff = f * (1.0 + vib * math.sin(vw * i)) if vib else f
        ph += ff / sr
        ph -= int(ph)
        if shape == 'sine':
            v = math.sin(TAU * ph)
        elif shape == 'tri':
            v = 4.0 * abs(ph - 0.5) - 1.0
        elif shape == 'saw':
            # The jump of the saw is rounded over one sample each side, which
            # takes away most of the false tones a plain saw makes.
            v = 2.0 * ph - 1.0
            dt = ff / sr if vib else f / sr
            if ph < dt:
                q = ph / dt
                v -= q + q - q * q - 1.0
            elif ph > 1.0 - dt:
                q = (ph - 1.0) / dt
                v -= q * q + q + q + 1.0
        elif shape == 'square':
            v = 1.0 if ph < 0.5 else -1.0
        else:
            v = 1.0 if ph < 0.18 else -0.22
        out[i] = v
        f *= r
    return out


def decay(x, sr, t60, attack=0.002, hold=0.0):
    """Quick rise, optional hold, then ring out to -60 dB in t60 seconds."""
    a = max(1, int(attack * sr))
    h = a + int(hold * sr)
    d = 10.0 ** (-3.0 / (t60 * sr))
    e = 1.0
    for i in range(len(x)):
        if i < a:
            x[i] *= i / a
        elif i >= h:
            x[i] *= e
            e *= d
    return x


def swell(x, sr, attack, release):
    """Smooth rise at the start and smooth fall at the end."""
    n = len(x)
    a = max(1, int(attack * sr))
    r = max(1, int(release * sr))
    for i in range(min(a, n)):
        x[i] *= 0.5 - 0.5 * math.cos(math.pi * i / a)
    for i in range(min(r, n)):
        x[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / r)
    return x


def fade_in(x, sr, seconds):
    a = max(1, int(seconds * sr))
    for i in range(min(a, len(x))):
        x[i] *= i / a
    return x


def fade_out(x, sr, seconds):
    n = len(x)
    r = max(1, int(seconds * sr))
    for i in range(min(r, n)):
        x[n - 1 - i] *= i / r
    return x


def shape(x, points):
    """Multiply by a volume curve given as [(position 0..1, level), ...]."""
    n = len(x)
    k = 0
    for i in range(n):
        p = i / n
        while k + 2 < len(points) and p >= points[k + 1][0]:
            k += 1
        p0, v0 = points[k]
        p1, v1 = points[k + 1]
        t = 0.0 if p1 <= p0 else min(1.0, max(0.0, (p - p0) / (p1 - p0)))
        x[i] *= v0 + (v1 - v0) * t
    return x


def lp1(x, sr, fc, wrap=False):
    """Gentle low-pass (6 dB per octave). With wrap, the filter is run
    around the loop once first so the ends meet."""
    a = 1.0 - math.exp(-TAU * fc / sr)
    y = 0.0
    if wrap:
        for v in x:
            y += a * (v - y)
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y += a * (v - y)
        out[i] = y
    return out


def hp1(x, sr, fc, wrap=False):
    low = lp1(x, sr, fc, wrap)
    return [v - l for v, l in zip(x, low)]


def biquad(x, sr, kind, fc, q=0.707, wrap=False):
    """Standard two-pole filter: kind is 'lp', 'hp' or 'bp'."""
    fc = min(fc, sr * 0.45)
    w = TAU * fc / sr
    al = math.sin(w) / (2.0 * q)
    cs = math.cos(w)
    if kind == 'lp':
        b0, b1, b2 = (1 - cs) / 2, 1 - cs, (1 - cs) / 2
    elif kind == 'hp':
        b0, b1, b2 = (1 + cs) / 2, -(1 + cs), (1 + cs) / 2
    else:
        b0, b1, b2 = al, 0.0, -al
    a0 = 1 + al
    b0 /= a0
    b1 /= a0
    b2 /= a0
    a1 = -2 * cs / a0
    a2 = (1 - al) / a0
    x1 = x2 = y1 = y2 = 0.0
    if wrap:
        for v in x:
            y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = v
            y2 = y1
            y1 = y
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = v
        y2 = y1
        y1 = y
        out[i] = y
    return out


def sweep(x, sr, f0, f1, q=2.0, kind='bp'):
    """A filter whose frequency glides from f0 to f1 while the sound plays
    (the 'wah' and 'whoosh' maker). Runs twice per sample to stay stable."""
    n = len(x)
    r = (f1 / f0) ** (1.0 / max(1, n))
    f = f0
    damp = 1.0 / q
    low = band = 0.0
    out = [0.0] * n
    sr2 = sr * 2.0
    for i in range(n):
        k = 2.0 * math.sin(math.pi * min(f, sr * 0.3) / sr2)
        v = x[i]
        low += k * band
        high = v - low - damp * band
        band += k * high
        low += k * band
        high = v - low - damp * band
        band += k * high
        out[i] = band if kind == 'bp' else (low if kind == 'lp' else high)
        f *= r
    return out


def sat(x, drive):
    """Warm overdrive: squashes peaks, adds a little grit."""
    k = 1.0 / math.tanh(drive)
    th = math.tanh
    return [th(v * drive) * k for v in x]


def reverb(x, sr, wet=0.25, room=0.78, damp=0.35, tail=0.0, wrap=False):
    """A short room made of four feedback delays and two smearing delays.
    tail adds seconds at the end for the echo to die in; wrap makes the echo
    of the end of a loop come back in at its start."""
    src = x + [0.0] * int(tail * sr)
    n = len(src)
    k = sr / 44100.0
    combs = [[0.0] * int(length * k) for length in (1116, 1277, 1422, 1557)]
    idx = [0, 0, 0, 0]
    store = [0.0, 0.0, 0.0, 0.0]
    aps = [[0.0] * int(length * k) for length in (556, 341)]
    aidx = [0, 0]
    out = [0.0] * n
    passes = 2 if wrap else 1
    d1 = 1.0 - damp
    for p in range(passes):
        for i in range(n):
            v = src[i]
            acc = 0.0
            for c in range(4):
                buf = combs[c]
                j = idx[c]
                y = buf[j]
                acc += y
                s = y * d1 + store[c] * damp
                store[c] = s
                buf[j] = v + s * room
                j += 1
                idx[c] = 0 if j >= len(buf) else j
            acc *= 0.25
            for a in range(2):
                buf = aps[a]
                j = aidx[a]
                y = buf[j]
                buf[j] = acc + y * 0.5
                acc = y - acc * 0.5
                j += 1
                aidx[a] = 0 if j >= len(buf) else j
            out[i] = v + acc * wet
    return out


def echo(x, sr, seconds, feedback=0.35, level=0.4, tail=0.0):
    src = x + [0.0] * int(tail * sr)
    d = max(1, int(seconds * sr))
    buf = [0.0] * d
    j = 0
    out = [0.0] * len(src)
    for i, v in enumerate(src):
        y = buf[j]
        buf[j] = v + y * feedback
        j += 1
        if j >= d:
            j = 0
        out[i] = v + y * level
    return out


def peak(x):
    return max(max(x), -min(x)) if x else 0.0


def rms(x):
    return math.sqrt(sum(v * v for v in x) / len(x)) if x else 0.0


def remove_dc(x):
    m = sum(x) / len(x)
    return [v - m for v in x]


def normalise(x, level):
    p = peak(x)
    if p <= 0.0:
        return x
    g = level / p
    return [v * g for v in x]


def resample(x, ratio):
    """Play back faster (ratio > 1) or slower, with straight-line filling in."""
    n = int(len(x) / ratio)
    out = [0.0] * n
    last = len(x) - 1
    for i in range(n):
        p = i * ratio
        j = int(p)
        if j >= last:
            out[i] = x[last]
        else:
            t = p - j
            out[i] = x[j] * (1.0 - t) + x[j + 1] * t
    return out
