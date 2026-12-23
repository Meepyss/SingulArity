"""Renderiza a trilha "Depois do expediente" e os sinais do laboratório.
Python 3, NumPy, SciPy e FFmpeg com libvorbis. Sem amostras externas.
"""
from pathlib import Path
import subprocess
import wave

import numpy as np
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[2] / "assets/audio"
RATE = 32000
BEAT = 60 / 96
FRAMES = round(64 * 4 * BEAT * RATE)
rng = np.random.default_rng(2017)

# Baixo e vozes superiores, em notas MIDI. Quatro frases de oito compassos.
A = [(38, 57, 61, 64, 66), (38, 57, 61, 64, 69), (35, 54, 57, 62, 64),
     (35, 54, 57, 61, 62), (31, 54, 59, 62, 69), (31, 54, 57, 59, 62),
     (33, 55, 59, 62, 64), (33, 55, 59, 61, 64)]
B = [(40, 55, 59, 62, 66), (40, 55, 59, 62, 69), (42, 57, 61, 64, 69),
     (35, 57, 61, 62, 66), (31, 54, 57, 59, 62), (38, 54, 57, 61, 64),
     (36, 55, 59, 62, 64), (33, 55, 59, 62, 64)]
C = [(35, 57, 61, 62, 66), (33, 57, 62, 64, 66), (31, 54, 57, 59, 62),
     (30, 54, 57, 61, 64), (40, 55, 59, 62, 66), (33, 55, 59, 61, 64),
     (38, 57, 61, 64, 66), (38, 57, 61, 64, 69)]

# Entradas no contratempo e espaços para a resposta do piano elétrico.
THEMES = [
    [(1.5, 69), (2.25, 73), (3, 76), (5.5, 74), (7.75, 69), (10, 66),
     (13, 64), (13.5, 66), (16, 71), (19.5, 69), (20.25, 66), (23, 62),
     (26, 64), (26.75, 69), (29, 73)],
    [(0, 71), (1.5, 74), (3.75, 78), (6, 76), (9, 73), (10.5, 69),
     (12, 66), (13.75, 69), (17.5, 71), (18, 74), (21, 73), (23, 69),
     (25.5, 67), (26.25, 71), (28, 69)],
    [(2, 66), (2.5, 69), (3.25, 73), (6, 74), (8.5, 71), (11, 69),
     (12.75, 64), (14, 61), (16, 62), (18.5, 66), (20, 64), (21.5, 61),
     (24, 62), (27, 69), (28.5, 64), (29.25, 66)],
]


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def tone(key, length, kind="keys"):
    t = clock(length)
    phase = 2 * np.pi * 440 * 2 ** ((key - 69) / 12) * t
    if kind == "pad":
        sound = (np.sin(phase * .998) + np.sin(phase * 1.002) +
                 .34 * np.sin(2 * phase + np.sin(t * 3))) * .45
        return sound * np.sin(np.pi * t / length) ** 1.7
    if kind == "bass":
        sound = np.sin(phase) + .26 * np.sin(2 * phase) + .12 * np.sin(3 * phase)
        return sound * np.minimum(t / .024, 1) * np.exp(-t * 1.3) * np.minimum((length-t)/.12, 1)
    bell = kind == "bell"
    fm = (.44 if bell else .28) * np.exp(-t * 7) * np.sin(phase * (3.01 if bell else 2))
    sound = np.sin(phase + fm) + .18 * np.sin(2.003 * phase) * np.exp(-t * 4)
    return sound * np.minimum(t / .006, 1) * np.exp(-t * (3.4 if bell else 1.8)) * np.minimum((length-t)/.04, 1)


def noise(length, low, high, decay):
    t = clock(length)
    filt = butter(2, [low, high], btype="band", fs=RATE, output="sos")
    return sosfilt(filt, rng.normal(size=t.size)) * np.exp(-t * decay) * np.minimum(t / .002, 1)


def add(track, beat, samples, gain, pan=0):
    # A cauda de uma nota no fim do ciclo continua no início.
    start = round(beat * BEAT * RATE) % FRAMES
    stereo = samples[:, None] * gain * np.sqrt([1 - pan, 1 + pan])
    n = min(len(samples), FRAMES - start)
    track[start:start+n] += stereo[:n]
    track[:len(samples)-n] += stereo[n:]


def encode(name, track, peak):
    track *= peak / np.max(np.abs(track))
    print(name, "RMS dB", round(10 * np.log10(np.mean(track ** 2)), 2))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                    "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                    str(OUT / (name + ".ogg"))], input=track.astype("<f4").tobytes(), check=True)


def music():
    bed = np.zeros((FRAMES, 2), dtype=np.float32)
    pulse = np.zeros_like(bed)
    t = clock(.44)
    kick = np.sin(2*np.pi*(55*t + 2.8*(1-np.exp(-35*t)))) * np.exp(-13*t) * np.minimum(t/.004, 1)
    for bar, chord in enumerate(A+A+B+A+C+B+C+A):
        start, section = bar * 4, bar // 8
        for i, key in enumerate(chord[1:]):
            pan = [-.48, .28, -.18, .43][i]
            add(bed, start-.85, tone(key, 3.9, "pad"), .14, pan)
            add(bed, start+i*.038, tone(key, 3), .22 if i < 3 else .14, -pan)
        add(bed, start, tone(chord[0], 2.65, "bass"), .42)
        if section in (1, 2, 5, 6) or bar % 4 == 2:
            for i, pos in enumerate([1.5, 2.25, 3.5]):
                add(bed, start+pos, tone(chord[1+i], 1.6), .12, .35-i*.35)
        # A bateria e o ostinato dividem o mesmo relógio da base.
        if bar % 8 != 7:
            for pos in ([0, 1.75, 2.5] if bar % 2 else [0, 2.5]):
                add(pulse, start+pos, kick, .36)
            for pos in (1, 3):
                add(pulse, start+pos+.022, noise(.21, 700, 4400, 30), .14)
                add(pulse, start+pos+.022, tone(55, .09), .09)
        for i in range(8 if bar % 8 != 7 else 4):
            pos = start+i*.5 + (i % 2)*.026
            add(pulse, pos, noise(.1, 6400, 11200, 65), .065 if i % 2 else .032, .28)
            if section != 4 and i in (1, 3, 4, 6):
                key = chord[[1, 3, 2, 4][(i+bar//2) % 4]]
                add(pulse, pos, tone(key, .45, "bell"), .105, -.42 if i < 4 else .42)
    for section, theme in enumerate([0, None, 1, 0, 2, None, 2, 0]):
        if theme is None:
            continue
        for i, (when, key) in enumerate(THEMES[theme]):
            if section == 7 and when > 21:
                break
            note = tone(key, 2.1, "bell")
            at = section * 32 + when
            add(bed, at, note, .29 if i % 3 else .36)
            for j in range(1, 4):
                add(bed, at+j*.75, note, .31 * .39**j, (-1)**j * .6)
    for delay, gain in [(.081, .09), (.137, .07), (.264, .05), (.41, .04)]:
        bed += np.roll(bed[:, ::-1], round(delay*RATE), axis=0) * gain
    encode("expediente", bed, .48)
    encode("pulso", pulse, .32)


def cue(name, notes, peak, texture=None):
    mix = np.zeros(RATE * 3)
    end = 0
    for at, key, length, gain in notes:
        sound = tone(key, length, "bell")
        i = round(at * RATE)
        mix[i:i+len(sound)] += sound * gain
        end = max(end, i+len(sound))
    if texture is not None:
        mix[:len(texture)] += texture
        end = max(end, len(texture))
    mix = mix[:end]
    mix[-160:] *= np.linspace(1, 0, 160)
    with wave.open(str(OUT / (name + ".wav")), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes((mix * peak * 32767 / np.max(np.abs(mix))).astype("<i2").tobytes())


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    music()
    cue("toque", [(0, 76, .052, .42)], .12, noise(.06, 1000, 6500, 120))
    cue("abrir", [(0, 62, .105, 1), (.042, 69, .14, .65)], .17)
    cue("fechar", [(0, 69, .085, .72), (.034, 62, .12, 1)], .14)
    cue("encaixe", [(0, 43, .14, 1), (.052, 62, .10, .56)], .30, noise(.14, 300, 3900, 45))
    cue("alerta", [(0, 66, .165, 1), (.16, 61, .29, .92)], .26)
    cue("pronto", [(0, 69, .31, 1), (.095, 74, .46, .88)], .22)
    cue("conquista", [(0, 62, .74, 1), (.115, 69, .79, .88), (.23, 73, .81, .72),
                      (.345, 78, 1.2, .62), (.345, 74, 1.32, .7)], .35)
    cue("fim", [(0, 57, .89, .95), (.29, 52, 1, .8), (.62, 47, 1.65, 1),
                (.63, 54, 1.48, .62)], .32)
