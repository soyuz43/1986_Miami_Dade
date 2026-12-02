"""Generate deterministic mono PCM audio assets for the project.

write_wav() limits peaks to 0.92 but does not amplify quieter samples. The
current rifle and shotgun presets reach that limit; the pistol preset remains
quieter, so crack_level and body_level affect timbre, envelope, and potentially
final level. Runtime cue gains also shape the relative mix. Do not re-level
samples before the listening pass.
"""

import math
import random
import wave
from pathlib import Path


RATE = 24000
PROJECT_ROOT = Path(__file__).resolve().parents[1]
OUTPUT = PROJECT_ROOT / "data" / "audio"


def write_wav(filename, samples, loop=False):
    if loop:
        fade_size = int(RATE * 0.12)
        fade_start = len(samples) - fade_size
        for offset in range(fade_size):
            blend = offset / max(fade_size - 1, 1)
            tail_index = fade_start + offset
            samples[tail_index] = samples[tail_index] * (1.0 - blend) + samples[offset] * blend
        samples = samples[fade_size:]
    peak = max((abs(sample) for sample in samples), default=1.0)
    scale = min(0.92 / peak, 1.0) if peak > 0.0 else 1.0
    pcm = bytearray()
    for sample in samples:
        value = max(-1.0, min(1.0, sample * scale))
        pcm.extend(int(value * 32767).to_bytes(2, byteorder="little", signed=True))
    with wave.open(str(OUTPUT / filename), "wb") as audio_file:
        audio_file.setnchannels(1)
        audio_file.setsampwidth(2)
        audio_file.setframerate(RATE)
        audio_file.writeframes(pcm)


def gunshot(seed, duration, low_frequency, crack_level, body_level):
    # Component levels shape the waveform before write_wav applies its peak limit.
    random_source = random.Random(seed)
    sample_count = int(RATE * duration)
    noise = [random_source.uniform(-1.0, 1.0) for _ in range(sample_count)]
    echo_delay = int(RATE * 0.075)
    samples = []
    for index, noise_value in enumerate(noise):
        time = index / RATE
        crack = noise_value * crack_level * math.exp(-time * 95.0)
        tail = noise_value * 0.20 * math.exp(-time * 17.0)
        body = math.sin(2.0 * math.pi * low_frequency * time) * body_level * math.exp(-time * 8.5)
        ring = math.sin(2.0 * math.pi * 720.0 * time) * 0.09 * math.exp(-time * 32.0)
        echo = 0.0
        if index >= echo_delay:
            echo = noise[index - echo_delay] * 0.13 * math.exp(-time * 10.0)
        samples.append(crack + tail + body + ring + echo)
    return samples


def footstep(seed, soft=False):
    random_source = random.Random(seed)
    duration = 0.24 if soft else 0.20
    samples = []
    for index in range(int(RATE * duration)):
        time = index / RATE
        noise = random_source.uniform(-1.0, 1.0)
        transient = noise * (0.16 if soft else 0.28) * math.exp(-time * (45.0 if soft else 58.0))
        thump = math.sin(2.0 * math.pi * (82.0 if soft else 67.0) * time) * 0.34 * math.exp(-time * 24.0)
        scrape = noise * 0.08 * math.exp(-time * 11.0) if soft else 0.0
        samples.append(transient + thump + scrape)
    return samples


def street_ambience():
    random_source = random.Random(861986)
    duration = 8.0
    samples = []
    filtered_noise = 0.0
    for index in range(int(RATE * duration)):
        time = index / RATE
        filtered_noise += (random_source.uniform(-1.0, 1.0) - filtered_noise) * 0.025
        traffic_swell = 0.5 + 0.5 * math.sin(2.0 * math.pi * 0.25 * time)
        traffic = (
            math.sin(2.0 * math.pi * 55.0 * time)
            + 0.45 * math.sin(2.0 * math.pi * 82.0 * time)
            + 0.25 * math.sin(2.0 * math.pi * 110.0 * time)
        ) * (0.008 + 0.018 * traffic_swell)
        samples.append(filtered_noise * 0.11 + traffic)
    return samples


def engine_idle():
    random_source = random.Random(1986)
    duration = 3.0
    samples = []
    for index in range(int(RATE * duration)):
        time = index / RATE
        rev = 0.82 + 0.12 * math.sin(2.0 * math.pi * time / duration)
        rumble = (
            math.sin(2.0 * math.pi * 48.0 * time)
            + 0.42 * math.sin(2.0 * math.pi * 96.0 * time + 0.3)
            + 0.18 * math.sin(2.0 * math.pi * 144.0 * time + 0.7)
        ) * 0.18 * rev
        vibration = random_source.uniform(-1.0, 1.0) * 0.018
        samples.append(rumble + vibration)
    return samples


def crash_impact(seed):
    random_source = random.Random(seed)
    duration = 0.95
    samples = []
    for index in range(int(RATE * duration)):
        time = index / RATE
        noise = random_source.uniform(-1.0, 1.0)
        initial_crunch = noise * 0.52 * math.exp(-time * 18.0)
        low_impact = math.sin(2.0 * math.pi * 44.0 * time) * 0.68 * math.exp(-time * 5.5)
        metal_rattle = math.sin(2.0 * math.pi * 410.0 * time) * 0.16 * math.exp(-time * 8.0)
        glassy_rattle = noise * 0.12 * math.exp(-max(time - 0.08, 0.0) * 4.0) if time >= 0.08 else 0.0
        samples.append(initial_crunch + low_impact + metal_rattle + glassy_rattle)
    return samples


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    # Component levels can affect final asset loudness when the peak limiter does
    # not engage; runtime cue gains also set relative loudness.
    write_wav("rifle_crack.wav", gunshot(14, 0.42, 76.0, 0.62, 0.30))
    write_wav("pistol_crack.wav", gunshot(38, 0.30, 92.0, 0.56, 0.23))
    write_wav("shotgun_boom.wav", gunshot(870, 0.58, 54.0, 0.64, 0.52))
    write_wav("footstep.wav", footstep(1986))
    write_wav("footstep_soft.wav", footstep(150, soft=True))
    write_wav("street_ambience.wav", street_ambience(), loop=True)
    write_wav("engine_idle.wav", engine_idle(), loop=True)
    write_wav("crash_impact.wav", crash_impact(1986))


if __name__ == "__main__":
    main()
