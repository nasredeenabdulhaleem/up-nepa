#!/usr/bin/env python3
"""Makes every sound of UP NEPA! from nothing but arithmetic.

    python3 tool/make_audio.py            # everything
    python3 tool/make_audio.py bolt kill  # only files whose name starts so

The synthesiser (tool/synth.py, tool/sounds.py, tool/music.py) uses only the
Python standard library, and the same run always gives the same sounds.
Short effects are written as WAV. Longer sounds and loops are written as MP3,
which needs the LAME encoder; the easiest way to get it is

    python3 -m venv /tmp/venv && /tmp/venv/bin/pip install lameenc
    /tmp/venv/bin/python tool/make_audio.py

(lameenc carries LAME inside it; this script talks to LAME directly so that
it can write the small header that lets players loop an MP3 without a gap.)

Output: assets/audio/*.wav and *.mp3, plus an uncompressed copy of every
sound in build/audio_masters/ for tool/check_audio.py to measure.
"""

import array
import os
import random
import sys
import time
import wave

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import music  # noqa: E402
import sounds  # noqa: E402
from synth import fade_in, fade_out, normalise, peak, remove_dc  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'audio')
MASTERS = os.path.join(ROOT, 'build', 'audio_masters')

FX = 22050  # sample rate of the short WAV effects
HI = 32000  # sample rate of everything that becomes MP3


class Sound:
    def __init__(self, name, make, level, sr=FX, mp3=0, loop=False, args=()):
        self.name = name
        self.make = make
        self.level = level  # loudest sample in the finished file (1.0 is full scale)
        self.sr = sr
        self.mp3 = mp3  # kilobits a second, or 0 for WAV
        self.loop = loop
        self.args = args

    @property
    def file(self):
        return self.name + ('.mp3' if self.mp3 else '.wav')


def _fx(name, make, level, **kw):
    return Sound(name, make, level, **kw)


def _mp3(name, make, level, kbps=48, **kw):
    return Sound(name, make, level, sr=HI, mp3=kbps, **kw)


# The levels are chosen against each other: the torch is the quietest thing
# (it fires all the time), the boss and UP NEPA! the loudest.
SOUNDS = (
    [_fx('bolt_%d' % v, sounds.bolt, 0.20, args=(v,)) for v in range(3)] +
    [_fx('hit', sounds.hit, 0.24)] +
    [_fx('kill_%d' % v, sounds.kill, 0.42, args=(v,)) for v in range(4)] +
    [_fx('pickup_%d' % v, sounds.pickup, 0.34, args=(v,)) for v in range(len(sounds.PICKUP_STEPS))] +
    [
        _fx('split', sounds.split, 0.32),
        _fx('warn', sounds.warn, 0.30),
        _fx('click', sounds.click, 0.36),
        _fx('block', sounds.block, 0.42),
        _fx('hurt', sounds.hurt, 0.72),
        _fx('boss_spark', sounds.boss_spark, 0.46),
        _fx('meter_full', sounds.meter_full, 0.5),
        _mp3('dash', sounds.dash, 0.42),
        _mp3('battery', sounds.battery, 0.46),
        _mp3('fuel', sounds.fuel, 0.5),
        _mp3('heal', sounds.heal, 0.46),
        _mp3('upgrade', sounds.upgrade, 0.5),
        _mp3('gen_start', sounds.gen_start, 0.5),
        _mp3('gen_loop', sounds.gen_loop, 0.2, loop=True),
        _mp3('gen_stop', sounds.gen_stop, 0.46),
        _mp3('mosquito', sounds.mosquito, 0.1, kbps=40, loop=True),
        _mp3('boss_arrive', sounds.boss_arrive, 0.88, kbps=56),
        _mp3('boss_slam', sounds.boss_slam, 0.88),
        _mp3('boss_summon', sounds.boss_summon, 0.5),
        _mp3('boss_dead', sounds.boss_dead, 0.88, kbps=56),
        _mp3('flicker', sounds.flicker, 0.5),
        _mp3('lights_out', sounds.lights_out, 0.4),
        _mp3('game_over', sounds.game_over, 0.6),
        _mp3('up_nepa', sounds.up_nepa, 0.86, kbps=64),
        _mp3('crickets', sounds.crickets, 0.2, loop=True),
        _mp3('music_bed', music.LAYERS['music_bed'], 0.26, loop=True),
        _mp3('music_perc', music.LAYERS['music_perc'], 0.36, kbps=56, loop=True),
        _mp3('music_bass', music.LAYERS['music_bass'], 0.22, kbps=40, loop=True),
        _mp3('music_guitar', music.LAYERS['music_guitar'], 0.32, loop=True),
        _mp3('music_boss', music.LAYERS['music_boss'], 0.34, loop=True),
        _mp3('music_bright', music.LAYERS['music_bright'], 0.66, kbps=64, loop=True),
    ]
)


def render(s):
    """Make one sound as 16-bit samples."""
    rng = random.Random('up-nepa/' + s.name)
    if s.make.__module__ == 'music':
        x = s.make()
    else:
        x = s.make(s.sr, rng, *s.args)
    x = normalise(remove_dc(x), s.level)
    if not s.loop:
        # No sound may start or stop on a step: that is heard as a click.
        fade_in(x, s.sr, 0.001)
        fade_out(x, s.sr, 0.003)
    assert peak(x) < 0.999, s.name
    return array.array('h', [int(round(v * 32767.0)) for v in x])


def write_wav(path, pcm, sr):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def _lame():
    """LAME's own programming interface, from inside the lameenc package."""
    import ctypes

    import lameenc
    lib = ctypes.CDLL(lameenc.__file__)
    lib.lame_init.restype = ctypes.c_void_p
    lib.lame_get_lametag_frame.restype = ctypes.c_size_t
    lib.lame_get_lametag_frame.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t]
    lib.lame_encode_buffer.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int,
                                       ctypes.c_void_p, ctypes.c_int]
    lib.lame_encode_flush.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int]
    for name in ('lame_init_params', 'lame_close'):
        getattr(lib, name).argtypes = [ctypes.c_void_p]
    return lib, ctypes


def encode_mp3(pcm, sr, kbps):
    """One channel, constant bit rate, best quality setting, with the LAME
    header that tells a player how many samples of padding to skip at each
    end. With that header a looped MP3 has no gap. (At 32 kHz the header
    needs a bit rate of 40 or more to fit; below that LAME leaves it out.)"""
    assert kbps >= 40
    lib, ctypes = _lame()
    g = ctypes.c_void_p(lib.lame_init())
    settings = (('lame_set_in_samplerate', sr), ('lame_set_out_samplerate', sr), ('lame_set_num_channels', 1),
                ('lame_set_mode', 3), ('lame_set_brate', kbps), ('lame_set_quality', 0), ('lame_set_bWriteVbrTag', 1))
    for name, value in settings:
        f = getattr(lib, name)
        f.argtypes = [ctypes.c_void_p, ctypes.c_int]
        if f(g, value) != 0:
            raise RuntimeError(name)
    if lib.lame_init_params(g) < 0:
        raise RuntimeError('lame_init_params')
    n = len(pcm)
    samples = (ctypes.c_short * n).from_buffer_copy(pcm.tobytes())
    out = ctypes.create_string_buffer(int(1.25 * n) + 7200)
    size = lib.lame_encode_buffer(g, samples, samples, n, out, len(out))
    if size < 0:
        raise RuntimeError('lame_encode_buffer')
    data = out.raw[:size]
    size = lib.lame_encode_flush(g, out, len(out))
    data += out.raw[:size]
    size = lib.lame_get_lametag_frame(g, out, len(out))
    header = out.raw[:size]
    lib.lame_close(g)
    # LAME left an empty frame at the front for exactly this header.
    return header + data[len(header):]


def main():
    wanted = sys.argv[1:]
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(MASTERS, exist_ok=True)
    total = 0
    for s in SOUNDS:
        if wanted and not any(s.name.startswith(w) for w in wanted):
            continue
        t = time.time()
        pcm = render(s)
        write_wav(os.path.join(MASTERS, s.name + '.wav'), pcm, s.sr)
        path = os.path.join(OUT, s.file)
        if s.mp3:
            with open(path, 'wb') as f:
                f.write(encode_mp3(pcm, s.sr, s.mp3))
        else:
            write_wav(path, pcm, s.sr)
        size = os.path.getsize(path)
        total += size
        print('%-18s %6.2f s %7d bytes  (%.1f s to make)' % (s.file, len(pcm) / s.sr, size, time.time() - t))
    print('total %d bytes' % total)


if __name__ == '__main__':
    main()
