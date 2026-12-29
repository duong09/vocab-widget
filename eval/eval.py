"""Đo độ chính xác chấm phát âm trên speechocean762 (CC BY 4.0): 5.000 câu, năm chuyên gia chấm từng âm.

Bước này chỉ tính đặc trưng và lưu lại, fit.py học thang điểm rồi báo kết quả.
Chạy: python eval.py <thư mục dữ liệu> <model.onnx> <vocab.json> <gop_features> <thư mục kết quả>
"""

import json
import struct
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
import onnxruntime as ort

data, model_path, vocab_path, tool, out = sys.argv[1:6]
data, out = Path(data), Path(out)
out.mkdir(parents=True, exist_ok=True)
log = open(out / "trich.txt", "w", encoding="utf-8")


def say(*a):
    print(*a, flush=True)
    print(*a, file=log, flush=True)


PHONES = (
    "AA AE AH AO AW AY B CH D DH EH ER EY F G HH IH IY JH K L M N NG OW OY P R S SH T TH UH UW V W Y Z ZH".split()
)
# Ký hiệu espeak của model ứng với từng âm. Các âm có r đi kèm được tính cho cả nguyên âm lẫn R.
WANT = {
    "AA": "ɑː ɑ ɑːɹ ɒ", "AE": "æ", "AH": "ʌ ə ɐ ᵻ əl", "AO": "ɔː ɔ ɔːɹ oːɹ ɑː ɒ", "AW": "aʊ", "AY": "aɪ aɪɚ", "B": "b",
    "CH": "tʃ", "D": "d ɾ", "DH": "ð", "EH": "ɛ ɛɹ e", "ER": "ɚ ɜː ɜ", "EY": "eɪ", "F": "f", "G": "ɡ", "HH": "h",
    "IH": "ɪ ᵻ ɪɹ", "IY": "iː i ɪɹ iə", "JH": "dʒ", "K": "k", "L": "l əl", "M": "m", "N": "n n̩", "NG": "ŋ",
    "OW": "oʊ oː", "OY": "ɔɪ", "P": "p", "R": "ɹ r ɑːɹ ɔːɹ oːɹ ɛɹ ɪɹ ʊɹ aɪɚ", "S": "s", "SH": "ʃ", "T": "t ɾ ʔ",
    "TH": "θ", "UH": "ʊ ʊɹ", "UW": "uː u", "V": "v", "W": "w", "Y": "j", "Z": "z", "ZH": "ʒ",
}
vocab = json.load(open(vocab_path, encoding="utf-8"))
classes = [[vocab[t] for t in WANT[p].split() if t in vocab] for p in PHONES]
say("Ký hiệu không có trong model:", {p: [t for t in WANT[p].split() if t not in vocab] for p in PHONES if any(t not in vocab for t in WANT[p].split())})
json.dump(classes, open(out / "classes.json", "w"))
index = {p: i for i, p in enumerate(PHONES)}

pipe = subprocess.Popen([tool], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
u32 = lambda *v: struct.pack(f"<{len(v)}I", *v)
pipe.stdin.write(u32(len(vocab), 0) + b"".join(u32(len(c), *c) for c in classes))

opts = ort.SessionOptions()
opts.intra_op_num_threads = 4
net = ort.InferenceSession(model_path, opts, providers=["CPUExecutionProvider"])
say("Đầu ra:", [(o.name, o.shape) for o in net.get_outputs()])
FEATURES = 10


def listen(audio):
    x = (audio - audio.mean()) / (audio.std() + 1e-7)
    logits, hidden = net.run(["logits", "hidden20"], {"input_values": x[None].astype(np.float32)})
    return logits[0].astype("<f4"), hidden[0]


def measure(heard, phones):
    logits, hidden = heard
    pipe.stdin.write(u32(len(logits), len(phones), *phones) + logits.tobytes())
    pipe.stdin.flush()
    n = struct.unpack("<I", pipe.stdout.read(4))[0]
    if n == 0:
        return None
    r = np.frombuffer(pipe.stdout.read(4 * n * (FEATURES + 2)), "<f4").reshape(n, FEATURES + 2)
    emb = np.stack([hidden[max(int(a) - 1, 0) : int(b) + 1].mean(0) for a, b in r[:, -2:]])
    return r[:, :FEATURES], emb.astype(np.float16)


scores = json.load(open(data / "resource" / "scores.json", encoding="utf-8"))
table = lambda f: dict(l.split(None, 1) for l in open(f, encoding="utf-8").read().splitlines() if l.strip())
strip = lambda w: [index[p.rstrip("0123456789")] for p in w["phones"]]
rng = np.random.default_rng(1)
lexicon = sorted({(w["text"], tuple(strip(w))) for s in scores.values() for w in s["words"]})


def load(split):
    root = data / split
    wavs, spk, age = table(root / "wav.scp"), table(root / "utt2spk"), table(root / "spk2age")
    items = []
    for utt, path in sorted(wavs.items()):
        with wave.open(str(data / path.strip())) as w:
            audio = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float32) / 32768
        s = scores[utt]
        heard = listen(audio)
        # Lần hai: giả vờ một từ trong câu là từ khác, để biết đọc sai hẳn từ thì điểm ra sao.
        k = int(rng.integers(len(s["words"])))
        text = s["words"][k]["text"]
        other = lexicon[int(rng.integers(len(lexicon)))]
        while other[0] == text or abs(len(other[1]) - len(s["words"][k]["phones"])) > 1:
            other = lexicon[int(rng.integers(len(lexicon)))]
        for swap in (-1, k):
            phones, human, words = [], [], []
            for i, w in enumerate(s["words"]):
                ph = list(other[1]) if i == swap else strip(w)
                words.append((len(phones), len(phones) + len(ph), 0 if i == swap else w["accuracy"], w["text"]))
                phones += ph
                human += [-1.0] * len(ph) if i == swap else w["phones-accuracy"]
            m = measure(heard, phones)
            if m is None:
                continue
            items.append(dict(utt=utt, age=int(age[spk[utt].strip()]), swap=swap, phones=np.array(phones), human=np.array(human),
                              words=words, x=m[0], emb=m[1]))
        if len(items) % 1000 == 0:
            print(split, len(items), flush=True)
    return items


import pickle

pickle.dump(dict(train=load("train"), test=load("test")), open(out / "dac-trung.pkl", "wb"))
