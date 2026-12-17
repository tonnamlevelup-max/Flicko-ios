"""Flicko Studio: แต่งเพลงบรรเลงสั้น ๆ ด้วยการสังเคราะห์เสียงล้วน (ไม่มีแซมเปิลจากที่อื่น)"""
import numpy as np, subprocess, sys, os
SR = 44100
rng = np.random.default_rng(7)

def note_hz(n):  # MIDI -> Hz
    return 440.0 * 2 ** ((n - 69) / 12)

def env(n, a, d, s=0.0, r=0.0):
    t = np.arange(n) / SR
    e = np.ones(n)
    ai = max(1, int(a * SR))
    e[:ai] = np.linspace(0, 1, ai)[:n] if ai <= n else np.linspace(0, 1, ai)[:n]
    rest = t[ai:] - a if ai < n else np.array([])
    if ai < n:
        e[ai:] = s + (1 - s) * np.exp(-rest / max(d, 1e-3))
    return e

def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x); acc = 0.0
    # one-pole IIR (vectorised via lfilter-style cumulative trick is complex; loop in chunks)
    from scipy.signal import lfilter
    return lfilter([1 - a], [1, -a], x)

def osc(kind, f, n, phase=0.0):
    t = np.arange(n) / SR
    p = (f * t + phase) % 1.0
    if kind == "sine": return np.sin(2 * np.pi * p)
    if kind == "saw": return 2 * p - 1
    if kind == "square": return np.where(p < 0.5, 1.0, -1.0)
    if kind == "tri": return 4 * np.abs(p - 0.5) - 1
    raise ValueError(kind)

def kick(n):
    t = np.arange(n) / SR
    f = 45 + 95 * np.exp(-t * 28)
    ph = np.cumsum(f) / SR
    return np.sin(2 * np.pi * ph) * np.exp(-t * 7.5)

def snare(n):
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    from scipy.signal import lfilter
    hp = noise - lfilter([0.15], [1, -0.85], noise)
    return 0.55 * hp * np.exp(-t * 18) + 0.4 * np.sin(2 * np.pi * 185 * t) * np.exp(-t * 25)

def hat(n, open_=False):
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    hp = np.diff(np.concatenate([[0], noise]))
    return 0.35 * hp * np.exp(-t * (14 if open_ else 55))

def clap(n):
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    e = sum(np.exp(-np.clip(t - d, 0, None) * 40) * (t >= d) for d in (0, 0.011, 0.022))
    return 0.35 * np.diff(np.concatenate([[0], noise])) * e

def place(buf, sig, start):
    s = int(start)
    if s >= len(buf): return
    e = min(len(buf), s + len(sig))
    buf[s:e] += sig[: e - s]

def render(spec, seconds=30.0):
    bpm = spec["bpm"]; beat = 60.0 / bpm; step = beat / 4
    n = int(seconds * SR)
    L = np.zeros(n); R = np.zeros(n)
    drums = np.zeros(n); bass = np.zeros(n); pad = np.zeros(n); lead = np.zeros(n)
    prog = spec["prog"]  # list of chords (MIDI note lists), one per bar
    bar = 4 * beat
    bars = int(np.ceil(seconds / bar))
    pat = spec["drums"]
    for b in range(bars):
        chord = prog[b % len(prog)]
        t0 = b * bar
        # drums
        for i in range(16):
            ts = (t0 + i * step) * SR
            if pat["kick"][i] == "x": place(drums, kick(int(0.45 * SR)) * 0.95, ts)
            if pat["snare"][i] == "x": place(drums, (clap if spec.get("clap") else snare)(int(0.3 * SR)) * 0.8, ts)
            if pat["hat"][i] in "xo":
                swing = spec.get("swing", 0) * step if i % 2 == 1 else 0
                place(drums, hat(int(0.25 * SR), pat["hat"][i] == "o") * 0.6, ts + swing * SR)
        # bass
        root = chord[0] - 24
        for i, ch in enumerate(spec["bassline"]):
            if ch == ".": continue
            nn = root + {"x": 0, "5": 7, "8": 12, "3": 3 if spec.get("minor") else 4}[ch]
            dur = int(step * 1.9 * SR)
            sig = osc(spec.get("bass_wave", "saw"), note_hz(nn), dur) * env(dur, 0.005, step * 1.2, 0.0)
            sig = lowpass(sig, spec.get("bass_cut", 600))
            place(bass, sig * 0.55, (t0 + i * step) * SR)
        # pad (whole bar)
        dur = int(bar * SR) + int(0.2 * SR)
        chord_sig = np.zeros(dur)
        for k, nn in enumerate(chord):
            for det in (-0.07, 0.07):
                chord_sig += osc(spec.get("pad_wave", "saw"), note_hz(nn) * 2 ** (det / 12), dur, phase=rng.random())
        chord_sig = lowpass(chord_sig / (2 * len(chord)), spec.get("pad_cut", 1400))
        chord_sig *= env(dur, spec.get("pad_attack", 0.25), 10, 1.0) * np.minimum(1, np.linspace(6, 0, dur))
        place(pad, chord_sig * spec.get("pad_gain", 0.32), t0 * SR)
        # lead arp
        arp = spec.get("arp")
        if arp:
            tones = chord + [c + 12 for c in chord]
            for i, ch in enumerate(arp):
                if ch == ".": continue
                nn = tones[int(ch) % len(tones)] + spec.get("arp_oct", 12)
                d = int(step * spec.get("arp_len", 0.9) * SR)
                sig = osc(spec.get("arp_wave", "square"), note_hz(nn), d) * env(d, 0.004, step * 0.8, 0.0)
                sig = lowpass(sig, spec.get("arp_cut", 3000))
                place(lead, sig * spec.get("arp_gain", 0.16), (t0 + i * step) * SR)
    # stereo mix
    delay = int(beat * 0.75 * SR)
    lead_d = np.concatenate([np.zeros(delay), lead[:-delay]]) * 0.35
    L = drums + bass + pad * 0.9 + lead + lead_d * 0.6
    R = drums + bass + pad * 1.1 + lead * 0.85 + lead_d
    if spec.get("lofi"):
        crackle = (rng.random(n) < 0.0009) * rng.standard_normal(n) * 0.25 + rng.standard_normal(n) * 0.004
        L = lowpass(L, 3800) + crackle; R = lowpass(R, 3800) + crackle
    mix = np.stack([L, R], axis=1)
    mix /= np.max(np.abs(mix)) + 1e-9
    mix *= 0.89
    fade = int(0.04 * SR)
    mix[:fade] *= np.linspace(0, 1, fade)[:, None]
    tail = int(1.2 * SR)
    mix[-tail:] *= np.linspace(1, 0, tail)[:, None]
    return mix

def chord(root, minor=False, seventh=False):
    c = [root, root + (3 if minor else 4), root + 7]
    if seventh: c.append(root + (10 if minor else 11))
    return c

H = lambda s: s.replace(" ", "")
SPECS = {
 "music_neon_drift": dict(bpm=100, minor=True, prog=[chord(57, True), chord(53), chord(60), chord(55)],
     drums=dict(kick=H("x... x... x... x..."), snare=H(".... x... .... x..."), hat=H("x.x. x.x. x.x. x.xo")),
     bassline=H("x.x8 x.x8 x.x8 x.x8"), arp=H("0123 4321 0123 4542"), arp_wave="saw", arp_cut=2600, pad_cut=1200),
 "music_sunny_steps": dict(bpm=120, prog=[chord(60), chord(67), chord(57, True), chord(65)],
     drums=dict(kick=H("x... ..x. x... ...."), snare=H(".... x... .... x..."), hat=H("x.x. x.x. x.x. x.x.")),
     bassline=H("x..5 ..x. x..5 .8.."), arp=H("0.2. 4.2. 1.3. 5.3."), arp_wave="tri", arp_gain=0.2, clap=True, pad_gain=0.24),
 "music_lofi_nap": dict(bpm=80, minor=True, swing=0.35, lofi=True,
     prog=[chord(62, True, True), chord(55, False, True), chord(60, False, True), chord(57, True, True)],
     drums=dict(kick=H("x... .... ..x. ...."), snare=H(".... x... .... x..."), hat=H("x.x. x.x. x.x. x.x.")),
     bassline=H("x... ...5 x... ...."), bass_wave="sine", arp=H("..2. ..1. ..3. ...."), arp_wave="sine",
     arp_gain=0.22, pad_wave="tri", pad_cut=900, pad_attack=0.4),
 "music_hype_train": dict(bpm=140, minor=True, prog=[chord(53, True), chord(53, True), chord(49), chord(51)],
     drums=dict(kick=H("x... .... ..x. .x.."), snare=H(".... .... x... ...."), hat=H("xxxx x.xx xxxx xxx.")),
     bassline=H("x... .... ..x. .x.."), bass_wave="sine", bass_cut=300, arp=H("0... 2... 1... 3..."),
     arp_wave="square", arp_gain=0.14, arp_oct=24, clap=True, pad_gain=0.2),
 "music_chill_wave": dict(bpm=90, prog=[chord(64, False, True), chord(61, True, True), chord(57, False, True), chord(59)],
     drums=dict(kick=H("x... .... x... ...."), snare=H(".... x... .... x..."), hat=H("..x. ..x. ..x. ..xo")),
     bassline=H("x... x... x... x..."), bass_wave="tri", arp=H("0.1. 2.3. 4.3. 2.1."), arp_wave="tri",
     arp_gain=0.15, pad_cut=1000, pad_attack=0.6, swing=0.2),
 "music_bounce_pop": dict(bpm=110, prog=[chord(62), chord(66, True), chord(59, True), chord(67)],
     drums=dict(kick=H("x..x ..x. x..x ..x."), snare=H(".... x... .... x..x"), hat=H("x.xx x.x. x.xx x.x.")),
     bassline=H("x.8. x.5. x.8. 5.x."), arp=H("0.2. 4.2. 0.3. 5.4."), arp_wave="square", arp_gain=0.13, clap=True),
}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, spec in SPECS.items():
        mix = render(spec)
        pcm = (np.clip(mix, -1, 1) * 32767).astype("<i2").tobytes()
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                        "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", os.path.join(out, name + ".m4a")],
                       input=pcm, check=True)
        print(name, "ok")
