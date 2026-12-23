"""Sons do SingulArity, sintetizados por script.

Este arquivo é a fonte: mudou um som aqui, rode de novo e versione o .wav.
Nada é gravado nem tirado de banco de sons, então não há licença de terceiro.

Uso, na raiz do repositório (precisa de numpy):
    python arte/som/sons.py assets/sons

Convenções: mono, 44,1 kHz, 16 bits, pico em -3 dBFS no mais forte. Os sons são
todos em dó maior, para combinarem quando tocam por cima um do outro.
"""
import os
import sys
import wave

import numpy as np

TAXA = 44100
sorteio = np.random.default_rng(7)  # semente fixa: o mesmo script dá o mesmo arquivo


def tempo(seg):
    return np.arange(int(TAXA * seg)) / TAXA


def freq(semitons):
    """Semitons acima do dó central."""
    return 261.63 * 2 ** (semitons / 12)


def sino(semitons, seg=0.6, brilho=0.35, queda=6.0):
    """Marimba com um pouco de sino: fundamental e dois parciais que somem antes."""
    t = tempo(seg)
    f = freq(semitons)
    y = np.sin(2 * np.pi * f * t) * np.exp(-queda * t)
    y += brilho * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-queda * 3.5 * t)
    y += brilho * 0.4 * np.sin(2 * np.pi * f * 9.2 * t) * np.exp(-queda * 7 * t)
    return y * np.minimum(1.0, t / 0.003)


def cama(notas, seg, sobe, desce):
    """Acorde macio: cada nota são três osciladores levemente desafinados."""
    t = tempo(seg)
    y = np.zeros_like(t)
    for n in notas:
        for desvio in (-0.06, 0.0, 0.07):
            f = freq(n + desvio)
            y += sum(np.sin(2 * np.pi * f * k * t + k * desvio * 40) / k ** 2.2 for k in range(1, 6))
    return y / len(notas) * np.minimum(1.0, t / sobe) * np.minimum(1.0, (seg - t) / desce)


def ruido(seg, grave, agudo):
    """Ruído numa faixa de frequências (corte suave, em Hz)."""
    n = int(TAXA * seg)
    f = np.fft.rfftfreq(n, 1 / TAXA)
    e = np.fft.rfft(sorteio.standard_normal(n))
    e *= 1 / (1 + (grave / np.maximum(f, 1)) ** 4) / (1 + (f / agudo) ** 4)
    y = np.fft.irfft(e, n)
    return y / np.abs(y).max()


def somar(seg, *partes):
    """partes = (início em segundos, som, volume)."""
    y = np.zeros(int(TAXA * seg))
    for inicio, som, volume in partes:
        i = int(TAXA * inicio)
        fim = min(len(y), i + len(som))
        y[i:fim] += som[:fim - i] * volume
    return y


def abertura():
    """A luz baixa: acorde que cresce e um sopro por cima."""
    t = tempo(1.8)
    sopro = ruido(1.8, 500, 3500) * (t / 1.8) ** 2 * np.minimum(1.0, (1.8 - t) / 0.25)
    return cama([-12, -5, 0, 7], 1.8, 1.1, 0.5) + 0.18 * sopro


def nota():
    """Resultado bom. O jogo sobe o tom a cada teste vencido."""
    return somar(0.7, (0, sino(12), 0.8), (0.05, sino(19, 0.6), 0.45))


def nota_baixa():
    """Teste perdido: curto e abafado, sem parecer erro."""
    return sino(0, 0.45, 0.08, 9.0)


def carta():
    """Uma manchete ou fala aparece."""
    t = tempo(0.12)
    return ruido(0.12, 700, 4500) * np.exp(-38 * t) + 0.5 * np.sin(2 * np.pi * 300 * t) * np.exp(-45 * t)


def batida():
    """Logo, título ou jornal que chega: grave curto, com um estalo macio."""
    t = tempo(0.5)
    f = 58 + 70 * np.exp(-28 * t)
    y = np.sin(2 * np.pi * np.cumsum(f) / TAXA) * np.exp(-9 * t)
    return somar(0.5, (0, y, 1.0), (0, ruido(0.08, 300, 2200) * np.exp(-60 * tempo(0.08)), 0.35))


def giro():
    """Papel girando: sopros curtos que aceleram."""
    y = np.zeros(int(TAXA * 0.75))
    quando, passo = 0.0, 0.16
    while quando < 0.6:
        n = tempo(0.13)
        sopro = ruido(0.13, 600, 3800) * np.sin(np.pi * n / 0.13) ** 2
        i = int(TAXA * quando)
        y[i:i + len(sopro)] += sopro[:len(y) - i] * (0.4 + quando)
        quando += passo
        passo *= 0.82
    return y


def palmas():
    """Umas trinta pessoas: cada palma é um estalo de ruído, com ritmo próprio."""
    seg = 2.6
    y = np.zeros(int(TAXA * seg))
    t = tempo(0.05)
    for _ in range(30):
        agudo = sorteio.uniform(1400, 3200)
        estalo = ruido(0.05, agudo * 0.45, agudo) * np.exp(-90 * t) * sorteio.uniform(0.4, 1.0)
        quando, passo = sorteio.uniform(0, 0.35), sorteio.uniform(0.15, 0.23)
        while quando < seg - 0.06:
            i = int(TAXA * quando)
            y[i:i + len(estalo)] += estalo * (1 - quando / seg) ** 0.8
            quando += passo * sorteio.uniform(0.88, 1.12)
    return y


def acorde():
    """Fim de um lançamento comum: resolve sem festa."""
    return somar(1.6, (0, cama([0, 4, 7], 1.6, 0.03, 1.2), 0.5), (0, sino(12, 1.2, queda=3.5), 0.5), (0.09, sino(16, 1.2, queda=3.5), 0.4))


def fanfarra():
    """Recorde: arpejo que sobe e um acorde cheio em cima."""
    partes = [(i * 0.11, sino(n, 0.9, 0.4, 4.5), 0.6) for i, n in enumerate((0, 4, 7, 12, 16))]
    partes += [(0.55, cama([-12, 0, 4, 7, 12], 2.0, 0.02, 1.5), 0.9)]
    partes += [(0.55, sino(n, 1.9, 0.4, 2.6), 0.45) for n in (12, 19, 24)]
    return somar(2.6, *partes)


# Som e volume de pico, em dBFS: o que toca várias vezes seguidas fica mais baixo.
SONS = {abertura: -9, nota: -7, nota_baixa: -9, carta: -14, palmas: -9, acorde: -6, fanfarra: -3, batida: -8, giro: -14}


def main():
    pasta = sys.argv[1]
    os.makedirs(pasta, exist_ok=True)
    for som, pico in SONS.items():
        y = som()
        y = y / np.abs(y).max() * 10 ** (pico / 20)
        fim = min(len(y), int(TAXA * 0.01))
        y[-fim:] *= np.linspace(1, 0, fim)  # sem estalo no corte
        with wave.open(os.path.join(pasta, som.__name__ + ".wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(TAXA)
            w.writeframes((y * 32767).astype("<i2").tobytes())
        rms = 20 * np.log10(np.sqrt(np.mean(y ** 2)))
        print("SOM %-11s %.2f s  pico %5.1f dB  média %5.1f dB" % (som.__name__, len(y) / TAXA, pico, rms))


main()
