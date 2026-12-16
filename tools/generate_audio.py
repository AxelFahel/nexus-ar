"""
NEXUS AR - Sintetizador de Audio Original (SFX, Trilha Ambiente e Locucoes PT-BR).
100% original (sintese DSP em Python/NumPy + TTS local Windows Maria pt-BR com filtro de radio tatico).
"""
import math
import subprocess
import wave
from pathlib import Path
import numpy as np

ROOT = Path(r"C:\Users\Aksel\projetos\nexus ar")
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
VOICE_DIR = ROOT / "assets" / "audio" / "voice"
MUSIC_DIR = ROOT / "assets" / "audio" / "music"

SR = 44100


def save_wav(path: Path, samples: np.ndarray, sr: int = SR):
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = np.max(np.abs(samples)) if len(samples) else 1.0
    if peak > 0.96:
        samples = samples * (0.94 / peak)
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def env_ad(n: int, attack: float, decay_pow: float = 2.0):
    t = np.linspace(0.0, 1.0, n)
    a_idx = max(1, int(n * attack))
    e = np.ones(n)
    e[:a_idx] = np.linspace(0.0, 1.0, a_idx)
    e[a_idx:] = (1.0 - np.linspace(0.0, 1.0, n - a_idx)) ** decay_pow
    return e


def sweep(dur: float, f0: float, f1: float, wave_type="sine", sr=SR):
    n = int(dur * sr)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Exponential frequency chirp
    if f0 > 0 and f1 > 0 and abs(f1 - f0) > 1e-3:
        k = (f1 / f0) ** (1.0 / dur)
        phase = 2.0 * math.pi * f0 * (k ** t - 1.0) / math.log(k)
    else:
        phase = 2.0 * math.pi * f0 * t
    if wave_type == "sine":
        return np.sin(phase)
    elif wave_type == "saw":
        return 2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0
    elif wave_type == "square":
        return np.sign(np.sin(phase))
    elif wave_type == "tri":
        return 2.0 * np.abs(2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0) - 1.0
    return np.sin(phase)


def lowpass(x: np.ndarray, alpha: float = 0.2):
    out = np.empty_like(x)
    prev = 0.0
    for i in range(len(x)):
        prev = prev + alpha * (x[i] - prev)
        out[i] = prev
    return out


def generate_sfx():
    rng = np.random.default_rng(42)

    # --- UI & Navigation ---
    # Splash intro (1.8s futuristic swell + chime)
    dur = 1.8
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    pad = (0.35 * np.sin(2*np.pi*110*t) + 0.25 * np.sin(2*np.pi*220*t) +
           0.22 * np.sin(2*np.pi*330*t) + 0.18 * np.sin(2*np.pi*440*t)) * env_ad(len(t), 0.35, 1.6)
    chime = sweep(0.65, 660, 1320, "tri") * env_ad(int(SR*0.65), 0.04, 2.2) * 0.45
    pad[int(SR*0.55):int(SR*0.55)+len(chime)] += chime
    save_wav(SFX_DIR / "splash_intro.wav", pad * 0.85)

    # UI click / hover / confirm / back / error
    save_wav(SFX_DIR / "ui_hover.wav", sweep(0.045, 920, 1280, "sine") * env_ad(int(SR*0.045), 0.1, 2.0) * 0.25)
    save_wav(SFX_DIR / "ui_click.wav", (sweep(0.065, 1250, 740, "tri") + 0.3*sweep(0.065, 2400, 1500, "sine")) * env_ad(int(SR*0.065), 0.05, 2.4) * 0.45)

    n1 = sweep(0.09, 680, 1020, "tri") * env_ad(int(SR*0.09), 0.05, 2.0)
    n2 = sweep(0.14, 1020, 1380, "sine") * env_ad(int(SR*0.14), 0.05, 2.0)
    save_wav(SFX_DIR / "ui_confirm.wav", np.concatenate([n1*0.45, n2*0.55]))

    save_wav(SFX_DIR / "ui_back.wav", sweep(0.11, 760, 420, "tri") * env_ad(int(SR*0.11), 0.05, 2.2) * 0.45)
    err = (sweep(0.24, 240, 165, "saw") * 0.45 + sweep(0.24, 252, 174, "square") * 0.25) * env_ad(int(SR*0.24), 0.03, 1.8)
    save_wav(SFX_DIR / "ui_error.wav", lowpass(err, 0.25) * 0.65)

    # Lobby events
    save_wav(SFX_DIR / "lobby_join.wav", np.concatenate([
        sweep(0.09, 523, 659, "sine") * env_ad(int(SR*0.09), 0.05, 1.5),
        sweep(0.16, 784, 1046, "tri") * env_ad(int(SR*0.16), 0.05, 2.0),
    ]) * 0.55)
    save_wav(SFX_DIR / "lobby_leave.wav", np.concatenate([
        sweep(0.09, 659, 523, "sine") * env_ad(int(SR*0.09), 0.05, 1.5),
        sweep(0.16, 440, 293, "tri") * env_ad(int(SR*0.16), 0.05, 2.0),
    ]) * 0.50)
    save_wav(SFX_DIR / "lobby_ready.wav", np.concatenate([
        sweep(0.07, 587, 880, "tri") * env_ad(int(SR*0.07), 0.05, 1.5),
        sweep(0.18, 880, 1174, "sine") * env_ad(int(SR*0.18), 0.05, 2.0),
    ]) * 0.6)

    # Countdown tick & go
    save_wav(SFX_DIR / "countdown_tick.wav", (sweep(0.12, 880, 860, "sine") + 0.35*sweep(0.12, 1760, 1720, "tri")) * env_ad(int(SR*0.12), 0.03, 2.5) * 0.6)
    go = (sweep(0.45, 587, 1175, "tri") * 0.45 + sweep(0.45, 880, 1760, "sine") * 0.4) * env_ad(int(SR*0.45), 0.04, 1.8)
    save_wav(SFX_DIR / "countdown_go.wav", go * 0.75)

    # --- 6 Unique Blaster Shots ---
    # 1. PULSE (Balanced crisp plasma pulse)
    dur = 0.22
    n = int(SR * dur)
    pulse = (sweep(dur, 1450, 220, "saw") * 0.45 + sweep(dur, 720, 140, "sine") * 0.45 +
             lowpass(rng.uniform(-1, 1, n), 0.35) * 0.25) * env_ad(n, 0.02, 2.6)
    save_wav(SFX_DIR / "fire_pulse.wav", pulse * 0.8)

    # 2. VOLT (Fast high-pitch electric zap)
    dur = 0.13
    n = int(SR * dur)
    volt = (sweep(dur, 2600, 480, "square") * 0.35 + sweep(dur, 1900, 620, "saw") * 0.4 +
            rng.uniform(-1, 1, n) * 0.18) * env_ad(n, 0.01, 3.0)
    save_wav(SFX_DIR / "fire_volt.wav", lowpass(volt, 0.45) * 0.75)

    # 3. NOVA (Heavy concentrated railgun beam)
    dur = 0.42
    n = int(SR * dur)
    nova = (sweep(dur, 980, 85, "saw") * 0.55 + sweep(dur, 320, 55, "sine") * 0.6 +
            lowpass(rng.uniform(-1, 1, n), 0.2) * 0.4) * env_ad(n, 0.015, 2.0)
    save_wav(SFX_DIR / "fire_nova.wav", nova * 0.88)

    # 4. ORBIT (Compact crisp laser sidearm)
    dur = 0.16
    n = int(SR * dur)
    orbit = (sweep(dur, 1950, 420, "tri") * 0.5 + sweep(dur, 980, 290, "sine") * 0.4) * env_ad(n, 0.015, 2.8)
    save_wav(SFX_DIR / "fire_orbit.wav", orbit * 0.75)

    # 5. TITAN (Deep thumping rotary plasma cannon)
    dur = 0.26
    n = int(SR * dur)
    titan = (sweep(dur, 520, 95, "saw") * 0.5 + sweep(dur, 180, 62, "square") * 0.4 +
             lowpass(rng.uniform(-1, 1, n), 0.15) * 0.45) * env_ad(n, 0.02, 2.2)
    save_wav(SFX_DIR / "fire_titan.wav", lowpass(titan, 0.3) * 0.85)

    # 6. SPECTRA (Harmonic experimental phase beam)
    dur = 0.28
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    mod = np.sin(2*np.pi*42*t) * 0.5 + 0.5
    spectra = (sweep(dur, 1850, 340, "sine") * 0.45 + sweep(dur, 2400, 680, "tri") * 0.35 * mod +
               sweep(dur, 610, 180, "saw") * 0.25) * env_ad(n, 0.02, 2.2)
    save_wav(SFX_DIR / "fire_spectra.wav", spectra * 0.8)

    # Dry fire click
    save_wav(SFX_DIR / "dry_fire.wav", lowpass(rng.uniform(-1, 1, int(SR*0.05)), 0.4) * env_ad(int(SR*0.05), 0.05, 3.0) * 0.55)

    # --- Reload & Swap ---
    save_wav(SFX_DIR / "reload_eject.wav", (sweep(0.24, 920, 320, "tri") * 0.45 + lowpass(rng.uniform(-1, 1, int(SR*0.24)), 0.25) * 0.35) * env_ad(int(SR*0.24), 0.04, 2.0) * 0.7)
    save_wav(SFX_DIR / "reload_insert.wav", (sweep(0.20, 360, 1080, "tri") * 0.5 + sweep(0.20, 180, 540, "sine") * 0.4) * env_ad(int(SR*0.20), 0.05, 1.8) * 0.7)
    save_wav(SFX_DIR / "reload_complete.wav", np.concatenate([
        sweep(0.08, 740, 1110, "sine") * env_ad(int(SR*0.08), 0.04, 1.6),
        sweep(0.22, 1110, 1480, "tri") * env_ad(int(SR*0.22), 0.04, 2.2),
    ]) * 0.72)
    save_wav(SFX_DIR / "weapon_swap.wav", (sweep(0.18, 280, 740, "sine") * 0.4 + lowpass(rng.uniform(-1, 1, int(SR*0.18)), 0.2) * 0.3) * env_ad(int(SR*0.18), 0.15, 2.0) * 0.65)

    # --- Combat Feedback ---
    save_wav(SFX_DIR / "hit_normal.wav", (sweep(0.085, 1650, 1180, "tri") * 0.55 + sweep(0.085, 2400, 1800, "sine") * 0.35) * env_ad(int(SR*0.085), 0.02, 2.8) * 0.75)
    save_wav(SFX_DIR / "hit_core.wav", np.concatenate([
        sweep(0.06, 1760, 2200, "sine") * env_ad(int(SR*0.06), 0.02, 2.0),
        sweep(0.14, 2200, 2960, "tri") * env_ad(int(SR*0.14), 0.02, 2.4),
    ]) * 0.8)
    save_wav(SFX_DIR / "hit_shield.wav", (sweep(0.16, 1320, 620, "sine") * 0.5 + sweep(0.16, 1980, 930, "tri") * 0.35) * env_ad(int(SR*0.16), 0.03, 2.2) * 0.7)
    save_wav(SFX_DIR / "hit_invalid.wav", sweep(0.10, 320, 220, "square") * env_ad(int(SR*0.10), 0.04, 2.2) * 0.35)

    # Damage taken (electronic thud + glitch)
    dur = 0.28
    n = int(SR * dur)
    dmg = (sweep(dur, 260, 68, "saw") * 0.55 + lowpass(rng.uniform(-1, 1, n), 0.22) * 0.5) * env_ad(n, 0.02, 2.2)
    save_wav(SFX_DIR / "damage_taken.wav", dmg * 0.85)

    # Critical HP gentle double heartbeat pulse
    hb1 = sweep(0.11, 160, 90, "sine") * env_ad(int(SR*0.11), 0.1, 2.0) * 0.5
    gap = np.zeros(int(SR*0.14))
    hb2 = sweep(0.14, 140, 75, "sine") * env_ad(int(SR*0.14), 0.1, 2.2) * 0.45
    save_wav(SFX_DIR / "hp_critical.wav", np.concatenate([hb1, gap, hb2]))

    # Eliminated power-down
    dur = 0.75
    n = int(SR * dur)
    elim = (sweep(dur, 640, 72, "saw") * 0.45 + sweep(dur, 320, 48, "sine") * 0.5 +
            lowpass(rng.uniform(-1, 1, n), 0.12) * 0.25) * env_ad(n, 0.03, 1.5)
    save_wav(SFX_DIR / "eliminated.wav", lowpass(elim, 0.28) * 0.85)

    # Respawn power-up
    dur = 0.55
    n = int(SR * dur)
    resp = (sweep(dur, 220, 1080, "sine") * 0.5 + sweep(dur, 440, 1480, "tri") * 0.35) * env_ad(n, 0.08, 1.6)
    save_wav(SFX_DIR / "respawn.wav", resp * 0.78)

    # Victory / Defeat / Draw stings
    def chord(freqs, dur):
        t = np.linspace(0, dur, int(SR * dur), endpoint=False)
        sig = sum(np.sin(2*np.pi*f*t) + 0.3*np.sin(4*np.pi*f*t) for f in freqs) / len(freqs)
        return sig * env_ad(len(t), 0.06, 1.5)

    vic = np.concatenate([
        chord([523.25, 659.25], 0.18),
        chord([659.25, 783.99], 0.18),
        chord([783.99, 1046.5, 1318.5], 0.75),
    ])
    save_wav(SFX_DIR / "victory_fanfare.wav", vic * 0.78)

    defeat = np.concatenate([
        chord([392.0, 466.16], 0.26),
        chord([349.23, 415.30], 0.26),
        chord([293.66, 349.23, 220.0], 0.75),
    ])
    save_wav(SFX_DIR / "defeat_sting.wav", defeat * 0.72)

    draw = np.concatenate([
        chord([440.0, 554.37], 0.22),
        chord([440.0, 659.25], 0.55),
    ])
    save_wav(SFX_DIR / "draw_sting.wav", draw * 0.7)

    # --- Futuristic Menu Ambient Synth Loop (seamless 8.0s loop) ---
    dur = 8.0
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    lfo = 0.5 + 0.5 * np.sin(2 * np.pi * (1.0 / dur) * t)
    lfo2 = 0.5 + 0.5 * np.sin(2 * np.pi * (2.0 / dur) * t + 0.8)
    # D minor 9 futuristic atmospheric pad (D2, A2, F3, C4, E4)
    pad = (
        0.30 * np.sin(2*np.pi*73.42*t) +
        0.22 * np.sin(2*np.pi*110.0*t) * (0.7 + 0.3*lfo) +
        0.18 * np.sin(2*np.pi*174.61*t) * (0.6 + 0.4*lfo2) +
        0.14 * np.sin(2*np.pi*261.63*t) * (0.5 + 0.5*lfo) +
        0.09 * np.sin(2*np.pi*329.63*t) * (0.4 + 0.6*lfo2)
    )
    # Soft rhythmic pulse (16 pulses over 8s = 120 BPM half notes)
    arp_freqs = [293.66, 349.23, 440.0, 523.25, 440.0, 349.23, 329.63, 261.63]
    arp = np.zeros(n)
    step = n // 16
    for i in range(16):
        f = arp_freqs[i % len(arp_freqs)]
        seg_t = np.linspace(0, dur/16.0, step, endpoint=False)
        arp[i*step:(i+1)*step] = 0.08 * np.sin(2*np.pi*f*seg_t) * env_ad(step, 0.05, 2.5)
    save_wav(MUSIC_DIR / "music_menu_ambient.wav", (pad * 0.45 + arp * 0.7))


def generate_ptbr_voices():
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    clips = {
        "voice_match_start": "Partida iniciada.",
        "voice_reloading": "Recarregando.",
        "voice_low_hp": "Vida crítica.",
        "voice_eliminated": "Jogador eliminado.",
        "voice_30s": "Últimos trinta segundos.",
        "voice_blue_wins": "Vitória da equipe azul.",
        "voice_orange_wins": "Vitória da equipe laranja.",
        "voice_green_wins": "Vitória da equipe verde.",
        "voice_purple_wins": "Vitória da equipe violeta.",
        "voice_match_end": "Fim de partida.",
    }
    ps_lines = [
        "Add-Type -AssemblyName System.Speech",
        "$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer",
        "$voice = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -eq 'pt-BR' } | Select-Object -First 1",
        "if ($voice) { $synth.SelectVoice($voice.VoiceInfo.Name) }",
        "$synth.Rate = 1",
    ]
    for name, text in clips.items():
        out_raw = VOICE_DIR / f"{name}_raw.wav"
        ps_lines.append(f'$synth.SetOutputToWaveFile("{out_raw}")')
        ps_lines.append(f'$synth.Speak("{text}")')
    ps_lines.append("$synth.Dispose()")
    subprocess.run(["powershell", "-NoProfile", "-Command", "\n".join(ps_lines)], check=True)

    # Apply subtle sci-fi tactical radio EQ & trim silence via ffmpeg
    for name in clips:
        raw_p = VOICE_DIR / f"{name}_raw.wav"
        out_p = VOICE_DIR / f"{name}.wav"
        if raw_p.exists():
            subprocess.run([
                "ffmpeg", "-y", "-loglevel", "error",
                "-i", str(raw_p),
                "-af", "highpass=f=280,lowpass=f=4200,acompressor=threshold=-16dB:ratio=3,aecho=0.8:0.7:18:0.15,silenceremove=start_periods=1:start_threshold=-45dB:stop_periods=1:stop_threshold=-45dB",
                "-ar", "44100", "-ac", "1", str(out_p)
            ], check=True)
            raw_p.unlink(missing_ok=True)


if __name__ == "__main__":
    generate_sfx()
    generate_ptbr_voices()
    print("Audio SFX, ambient music, and PT-BR voiceovers generated successfully!")
