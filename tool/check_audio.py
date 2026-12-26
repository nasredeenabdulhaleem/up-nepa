#!/usr/bin/env python3
"""Measures every file in assets/audio, for checking the sounds without ears.

    python3 tool/check_audio.py

For each file: length, loudest sample (peak), average loudness (RMS), the
loudest 50 ms, any constant offset (DC), and whether it clips. For loops it
also gives the jump from the last sample to the first, next to the biggest
jump between two neighbouring samples anywhere in the file: a seam is clean
when its jump is no bigger than what the sound does all the time.

MP3 files are decoded with macOS's `afconvert` when it is there (the same
decoder Safari uses); the decoded length is compared with the uncompressed
master in build/audio_masters/ (written by tool/make_audio.py) to prove the
MP3 padding is skipped. Without afconvert the masters are measured instead.

Exit code 1 if anything clips, has an offset, or a loop does not meet.
"""

import array
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, 'assets', 'audio')
MASTERS = os.path.join(ROOT, 'build', 'audio_masters')
LOOPS = ('gen_loop', 'mosquito', 'crickets', 'music_')


def read_wav(path):
    """Returns (samples of the first channel, sample rate)."""
    with open(path, 'rb') as f:
        d = f.read()
    i = 12
    channels, sr = 1, 0
    while i + 8 <= len(d):
        tag = d[i:i + 4]
        size = struct.unpack('<I', d[i + 4:i + 8])[0]
        if tag == b'fmt ':
            channels, sr = struct.unpack('<HI', d[i + 10:i + 16])
        elif tag == b'data':
            a = array.array('h')
            a.frombytes(d[i + 8:i + 8 + size - size % 2])
            return a[::channels], sr
        i += 8 + size + (size & 1)
    raise ValueError('no sound data in ' + path)


def db(v):
    return -99.9 if v <= 0 else 20.0 * math.log10(v)


def main():
    have_decoder = shutil.which('afconvert') is not None
    tmp = tempfile.mkdtemp()
    bad = []
    total = 0
    print('%-18s %7s %7s %7s %7s %7s %5s  %s' % ('file', 'secs', 'peak', 'rms', 'loud50', 'dc', 'clip', 'notes'))
    for name in sorted(os.listdir(ASSETS)):
        if not name.endswith(('.wav', '.mp3')):
            continue
        path = os.path.join(ASSETS, name)
        total += os.path.getsize(path)
        stem = name[:-4]
        notes = []
        master = os.path.join(MASTERS, stem + '.wav')
        if name.endswith('.mp3'):
            with open(path, 'rb') as f:
                head = f.read(3)
            if not (head[0] == 0xFF and head[1] & 0xE0 == 0xE0) and head != b'ID3':
                bad.append(name + ': not an MP3')
            if have_decoder:
                out = os.path.join(tmp, stem + '.wav')
                subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16', path, out], check=True)
                x, sr = read_wav(out)
                if os.path.exists(master):
                    m, _ = read_wav(master)
                    notes.append('decoded %d samples, master %d' % (len(x), len(m)))
                    if len(x) != len(m) and stem.startswith(LOOPS):
                        bad.append(name + ': decoded length differs from the master')
            elif os.path.exists(master):
                x, sr = read_wav(master)
                notes.append('measured from the master')
            else:
                print('%-18s cannot be decoded here' % name)
                continue
        else:
            x, sr = read_wav(path)
        n = len(x)
        peak = max(max(x), -min(x)) / 32768.0
        rms = math.sqrt(sum(v * v for v in x) / n) / 32768.0
        win = max(1, int(sr * 0.05))
        loud = 0.0
        for i in range(0, max(1, n - win + 1), max(1, win // 2)):
            seg = x[i:i + win]
            loud = max(loud, math.sqrt(sum(v * v for v in seg) / len(seg)) / 32768.0)
        dc = sum(x) / n / 32768.0
        clipped = sum(1 for v in x if v >= 32767 or v <= -32768)
        if clipped:
            bad.append(name + ': clips')
        if abs(dc) > 0.004:
            bad.append(name + ': constant offset')
        if stem.startswith(LOOPS):
            seam = abs(x[0] - x[-1]) / 32768.0
            step = max(abs(x[i + 1] - x[i]) for i in range(n - 1)) / 32768.0
            notes.insert(0, 'loop seam %.4f (largest step inside %.4f)' % (seam, step))
            if seam > step * 1.05 + 0.002:
                bad.append(name + ': the loop does not meet')
        else:
            edge = max(abs(x[0]), abs(x[-1])) / 32768.0
            if edge > 0.02:
                bad.append(name + ': starts or ends on a step')
        print('%-18s %7.2f %6.1fdB %6.1fdB %6.1fdB %7.4f %5d  %s' % (
            name, n / sr, db(peak), db(rms), db(loud), dc, clipped, '; '.join(notes)))
    shutil.rmtree(tmp, ignore_errors=True)
    print('total size of assets/audio: %d bytes (%.2f MB)' % (total, total / 1048576.0))
    for line in bad:
        print('PROBLEM: ' + line)
    print('all good' if not bad else '%d problems' % len(bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
