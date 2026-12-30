import array
import math
import random
import subprocess
import wave

text = "Hauke Haien baut den neuen Deich gegen den Willen vom Dorf. Elke Volkerts hält als Einzige zu ihm, obwohl die Leute hinter seinem Rücken tuscheln. Mich hat genervt, dass er so stur ist, aber irgendwie verstehe ich ihn auch. Der Schimmel ist für mich ein Zeichen dafür, dass keiner so richtig weiß, was echt ist und was nur Aberglaube."


def speak(name, rate):
    subprocess.run(["say", "-v", "Anna", "-r", str(rate), "-o", name, "--data-format=LEI16@16000", text], check=True)
    with wave.open(name) as file:
        return [value / 32768 for value in array.array("h", file.readframes(file.getnframes()))]


def write(name, samples):
    data = array.array("h", [max(-32768, min(32767, round(value * 32767))) for value in samples])
    with wave.open(name, "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(16000)
        file.writeframes(data.tobytes())


def muffled(samples, cutoff, passes):
    factor = 1 - math.exp(-2 * math.pi * cutoff / 16000)
    for _ in range(passes):
        value = 0.0
        output = []
        for sample in samples:
            value += factor * (sample - value)
            output.append(value)
        samples = output
    return samples


def noisy(samples, ratio):
    level = math.sqrt(sum(value * value for value in samples) / len(samples))
    noise = random.Random(4)
    return [value + noise.gauss(0, level * ratio) for value in samples]


write("klar.wav", speak("a.wav", 175))
write("leise.wav", [value * 0.006 for value in noisy(speak("a.wav", 175), 0.08)])
write("genuschelt.wav", noisy(muffled(speak("a.wav", 270), 900, 2), 0.12))
write("schlimm.wav", [value * 0.05 for value in noisy(muffled(speak("a.wav", 320), 600, 3), 0.3)])
