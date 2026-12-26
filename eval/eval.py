"""Đo độ chính xác chấm phát âm trên speechocean762 (CC BY 4.0): 5.000 câu, năm chuyên gia chấm từng âm.

Học thang điểm trên phần train, báo kết quả trên phần test mà thang điểm chưa thấy.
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
from scipy.stats import pearsonr
from sklearn.linear_model import Ridge
from sklearn.metrics import roc_auc_score
from sklearn.neural_network import MLPRegressor

data, model_path, vocab_path, tool, out = sys.argv[1:6]
data, out = Path(data), Path(out)
out.mkdir(parents=True, exist_ok=True)
log = open(out / "ket-qua.txt", "w", encoding="utf-8")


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
FEATURES = 8


def measure(audio, phones):
    x = (audio - audio.mean()) / (audio.std() + 1e-7)
    logits, hidden = net.run(["logits", "hidden20"], {"input_values": x[None].astype(np.float32)})
    logits, hidden = logits[0].astype("<f4"), hidden[0]
    pipe.stdin.write(u32(len(logits), len(phones), *phones) + logits.tobytes())
    pipe.stdin.flush()
    n = struct.unpack("<I", pipe.stdout.read(4))[0]
    if n == 0:
        return None
    r = np.frombuffer(pipe.stdout.read(4 * n * (FEATURES + 2)), "<f4").reshape(n, FEATURES + 2)
    emb = np.stack([hidden[max(int(a) - 1, 0) : int(b) + 1].mean(0) for a, b in r[:, -2:]])
    return r[:, :FEATURES], emb


scores = json.load(open(data / "resource" / "scores.json", encoding="utf-8"))
table = lambda f: dict(l.split(None, 1) for l in open(f, encoding="utf-8").read().splitlines() if l.strip())


def load(split, limit=None):
    root = data / split
    wavs, spk, age = table(root / "wav.scp"), table(root / "utt2spk"), table(root / "spk2age")
    items = []
    for k, (utt, path) in enumerate(sorted(wavs.items())):
        if limit and k % limit:
            continue
        with wave.open(str(data / path.strip())) as w:
            audio = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float32) / 32768
        s = scores[utt]
        phones, human, words = [], [], []
        for w in s["words"]:
            ph = [p.rstrip("0123456789") for p in w["phones"]]
            words.append((len(phones), len(phones) + len(ph), w["accuracy"], w["text"]))
            phones += [index[p] for p in ph]
            human += w["phones-accuracy"]
        m = measure(audio, phones)
        if m is None:
            continue
        items.append(dict(utt=utt, age=int(age[spk[utt].strip()]), phones=np.array(phones), human=np.array(human),
                          words=words, total=s["accuracy"], x=m[0], emb=m[1]))
        if len(items) % 500 == 0:
            print(split, len(items), flush=True)
    return items


train, test = load("train"), load("test")
say("Số câu:", len(train), "học,", len(test), "kiểm. Người lớn trong phần kiểm:", sum(i["age"] >= 16 for i in test))

flat = lambda items, k: np.concatenate([i[k] for i in items])
xtr, xte = flat(train, "x"), flat(test, "x")
ytr, yte = flat(train, "human"), flat(test, "human")
ptr, pte = flat(train, "phones"), flat(test, "phones")
etr, ete = flat(train, "emb"), flat(test, "emb")
bad = yte < 1.5
say(f"Số âm: {len(ytr)} học, {len(yte)} kiểm, {bad.mean():.1%} âm bị chấm sai")
for k in range(FEATURES):
    say(f"  đặc trưng {k}: AUC {roc_auc_score(bad, -xte[:, k]):.3f}, tương quan {pearsonr(xte[:, k], yte)[0]:.3f}")

mean, std = xtr.mean(0), xtr.std(0) + 1e-6
emean = etr.mean(0)
sample = np.random.default_rng(0).choice(len(etr), 40000, replace=False)
_, _, vt = np.linalg.svd(etr[sample] - emean, full_matrices=False)
results = {}
for dims in (0, 16, 48):
    basis = vt[:dims]
    escale = ((etr[sample] - emean) @ basis.T).std(0) + 1e-6 if dims else np.zeros(0)

    def inputs(x, e, p):
        parts = [(x - mean) / std, np.eye(39, dtype=np.float32)[p]]
        if dims:
            parts.append((e - emean) @ basis.T / escale)
        return np.concatenate(parts, 1).astype(np.float32)

    net_phone = MLPRegressor((48, 24), alpha=1e-3, early_stopping=True, random_state=0, batch_size=512)
    net_phone.fit(inputs(xtr, etr, ptr), ytr)
    guess = net_phone.predict(inputs(xte, ete, pte))
    say(f"Mạng nhỏ, {dims} chiều ẩn: AUC {roc_auc_score(bad, -guess):.3f}, tương quan {pearsonr(guess, yte)[0]:.3f}")
    results[dims] = (net_phone, inputs, basis, escale)

np.savez_compressed(
    out / "dac-trung.npz", xtr=xtr, xte=xte, ytr=ytr, yte=yte, ptr=ptr, pte=pte,
    etr=((etr - emean) @ vt[:48].T).astype(np.float16), ete=((ete - emean) @ vt[:48].T).astype(np.float16), emean=emean, basis=vt[:48],
)
meta = lambda items: [dict(utt=i["utt"], age=i["age"], words=i["words"], total=i["total"], n=len(i["phones"])) for i in items]
json.dump(dict(train=meta(train), test=meta(test)), open(out / "cau.json", "w"))


def phrases(items, guess, size):
    """Cắt thành cụm `size` từ liền nhau, như cụm trong app. Điểm người: trung bình điểm từ, thang 10."""
    rows, at = [], 0
    for i in items:
        g = guess[at : at + len(i["phones"])]
        at += len(g)
        w = i["words"]
        for k in range(0, len(w) - size + 1, size):
            part = w[k : k + size]
            a, b = part[0][0], part[-1][1]
            per = [g[x:y].mean() for x, y, _, _ in part]
            rows.append([g[a:b].mean(), np.sort(g[a:b])[: max(1, (b - a) // 4)].mean(), min(per), i["age"], np.mean([p[2] for p in part])])
    return np.array(rows)


for dims in (0, 16, 48):
    net_phone, inputs, _, _ = results[dims]
    gtr, gte = net_phone.predict(inputs(xtr, etr, ptr)), net_phone.predict(inputs(xte, ete, pte))
    for size in (2, 3, 4):
        a, b = phrases(train, gtr, size), phrases(test, gte, size)
        r = Ridge(1.0).fit(a[:, :3], a[:, 4])
        p, h = r.predict(b[:, :3]), b[:, 4]
        adult = b[:, 3] >= 16
        say(f"Cụm {size} từ, {dims} chiều ẩn: tương quan {pearsonr(p, h)[0]:.3f}, người lớn {pearsonr(p[adult], h[adult])[0]:.3f}")
log.close()
