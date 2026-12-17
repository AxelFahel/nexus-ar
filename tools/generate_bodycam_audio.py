"""
NEXUS AR Bodycam - Sintetizador de Audio Espacial e Cinematografico (original DSP NumPy).
Gera SFX taticos realistas com punch mecanico, reverberacao curta de ambiente externo,
cliques metalicos de recarga, impacto visceral abafado e bipe PTT de radio de lapela.
"""
import math
import wave
from pathlib import Path
import numpy as np

ROOT = Path(r"C:\Users\Aksel\projetos\nexus ar")
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
SR = 44100


def save_wav(path: Path, samples: np.ndarray):
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = np.max(np.abs(samples)) if len(samples) else 1.0
    if peak > 0.95:
        samples = samples * (0.93 / peak)
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def add_room_reverb(sig: np.ndarray, tail_sec: float = 0.42, wet: float = 0.32) -> np.ndarray:
    """Multi-tap early reflections + exponential diffused outdoor courtyard reverb tail."""
    out = np.zeros(len(sig) + int(SR * tail_sec))
    out[:len(sig)] += sig
    taps = [(0.017, 0.42), (0.031, 0.34), (0.053, 0.25), (0.089, 0.19), (0.141, 0.13), (0.211, 0.08)]
    for delay_s, gain in taps:
        d = int(delay_s * SR)
        if d + len(sig) <= len(out):
            out[d:d + len(sig)] += sig * gain * wet
    # Diffused low-passed tail
    rng = np.random.default_rng(77)
    ir_len = int(SR * tail_sec)
    t = np.linspace(0, tail_sec, ir_len)
    ir = rng.uniform(-1, 1, ir_len) * np.exp(-t * 9.5) * 0.08 * wet
    conv = np.convolve(sig, ir)[:len(out)]
    out[:len(conv)] += conv
    return out


def env_exp(n: int, attack_s: float, decay_rate: float) -> np.ndarray:
    t = np.linspace(0, n / SR, n, endpoint=False)
    a = np.minimum(1.0, t / max(1e-4, attack_s))
    return a * np.exp(-t * decay_rate)


def lowpass(x: np.ndarray, alpha: float) -> np.ndarray:
    out = np.empty_like(x)
    p = 0.0
    for i in range(len(x)):
        p += alpha * (x[i] - p)
        out[i] = p
    return out


def generate_bodycam_audio():
    rng = np.random.default_rng(2026)

    # 1. Bodycam Tactical Pulse Shot: crisp mechanical bolt snap + sub-bass pneumatic thump + restrained plasma crack + outdoor tail
    dur = 0.22
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    sub_thump = np.sin(2 * np.pi * (140.0 * np.exp(-t * 22.0) + 42.0) * t) * env_exp(n, 0.002, 26.0) * 0.90
    bolt_crack = lowpass(rng.uniform(-1, 1, n), 0.55) * env_exp(n, 0.001, 48.0) * 0.85
    mid_snap = np.sin(2 * np.pi * (860.0 * np.exp(-t * 38.0) + 180.0) * t) * env_exp(n, 0.0015, 36.0) * 0.38
    mech_tail = lowpass(rng.uniform(-1, 1, n), 0.25) * env_exp(n, 0.008, 16.0) * 0.30
    shot = add_room_reverb(sub_thump + bolt_crack + mid_snap + mech_tail, tail_sec=0.45, wet=0.38)
    save_wav(SFX_DIR / "bodycam_fire.wav", shot)

    # 2. Bodycam Mechanical Reload Click / Latch Eject (metallic slide + housing clack)
    dur = 0.28
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    click1 = (rng.uniform(-1, 1, n) * 0.5 + np.sin(2*np.pi*1650*t) * 0.35 + np.sin(2*np.pi*2840*t) * 0.25) * env_exp(n, 0.001, 55.0)
    shift = int(0.085 * SR)
    click2 = np.zeros(n)
    m = n - shift
    tm = np.linspace(0, m / SR, m, endpoint=False)
    click2[shift:] = (lowpass(rng.uniform(-1, 1, m), 0.4) * 0.5 + np.sin(2*np.pi*940*tm) * 0.4) * env_exp(m, 0.002, 32.0)
    save_wav(SFX_DIR / "bodycam_reload_eject.wav", add_room_reverb(click1 * 0.7 + click2 * 0.85, tail_sec=0.18, wet=0.22))

    # 3. Bodycam Mechanical Cell Seat & Lock (heavy tactile lock + subtle capacitor hum)
    dur = 0.30
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    thud = np.sin(2*np.pi*190*t) * env_exp(n, 0.002, 28.0) * 0.7
    clack = (rng.uniform(-1, 1, n) * 0.45 + np.sin(2*np.pi*2200*t) * 0.35) * env_exp(n, 0.001, 60.0)
    charge = np.sin(2*np.pi*(220 + 480*t)*t) * env_exp(n, 0.04, 8.5) * 0.22
    save_wav(SFX_DIR / "bodycam_reload_lock.wav", add_room_reverb(thud + clack * 0.8 + charge, tail_sec=0.22, wet=0.25))

    # 4. Bodycam Visceral Damage Impact (deep chest vest thump + muffled shock)
    dur = 0.42
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    impact = np.sin(2*np.pi*(115*np.exp(-t*12.0) + 36.0)*t) * env_exp(n, 0.004, 11.0) * 0.95
    fabric = lowpass(rng.uniform(-1, 1, n), 0.14) * env_exp(n, 0.005, 14.0) * 0.65
    save_wav(SFX_DIR / "bodycam_damage.wav", impact + fabric)

    # 5. Bodycam Tactical Radio Squelch / PTT Beep (authentic chest-mounted radio cue)
    dur = 0.11
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    beep = np.sin(2*np.pi*1380*t) * env_exp(n, 0.003, 24.0) * 0.42
    squelch = lowpass(rng.uniform(-1, 1, n), 0.45) * env_exp(n, 0.001, 35.0) * 0.25
    save_wav(SFX_DIR / "bodycam_radio_beep.wav", beep + squelch)

    # 6. Bodycam Tactile Footstep / Movement Micro-Foley (used subtly on real step peaks)
    dur = 0.14
    n = int(SR * dur)
    step = lowpass(rng.uniform(-1, 1, n), 0.12) * env_exp(n, 0.006, 28.0) * 0.45
    save_wav(SFX_DIR / "bodycam_step.wav", step)

    print("Bodycam cinematic audio SFX generated cleanly!")


if __name__ == "__main__":
    generate_bodycam_audio()
