import json, re, time, urllib.request, os, numpy as np, soundfile as sf, onnxruntime as ort
H = "https://huggingface.co/"
R = "onnx-community/Kokoro-82M-v1.0-ONNX"
def get(url, path):
    if not os.path.exists(path): urllib.request.urlretrieve(url, path)
    return path
tree = json.load(urllib.request.urlopen(f"{H}api/models/{R}/tree/main/onnx"))
for t in tree: print(t["path"], round(t["size"] / 1e6, 1), t.get("lfs", {}).get("oid"))
get(f"{H}hexgrad/Kokoro-82M/resolve/main/config.json", "config.json")
vocab = json.load(open("config.json"))["vocab"]
print("vocab", "".join(vocab))
VOICES = ["af_heart", "af_bella", "am_michael", "am_fenrir", "am_puck"]
style = {}
for v in VOICES:
    get(f"{H}{R}/resolve/main/voices/{v}.bin", v + ".bin")
    style[v] = np.fromfile(v + ".bin", dtype=np.float32).reshape(-1, 1, 256)

WEAK = set("a an the of to and for your from in on at by with as is are was were be been am do does did has have had can could will would shall should may might must i you he she it we they me him her us them my his its our their that than or but if so there".split())
VOW = "ɑæʌɔaɛɝeɪioʊuəɚ"
def convert(ipa, text):
    """IPA của app sang cách ghi của Kokoro: dấu nhấn đứng ngay trước nguyên âm, âm đôi là một ký hiệu."""
    words = text.split()
    ws = ipa.strip("/").split(" ")
    out = []
    flat = [w for w in re.split(r"[\s]+", text) if re.search(r"\w", w)]
    for i, w in enumerate(ws):
        t = flat[i] if len(flat) == len(ws) else ""
        bare = re.sub(r"[^\w']", "", t.lower())
        if "ˈ" not in w and bare not in WEAK: w = "ˈ" + w
        r, mark = "", ""
        for c in w:
            if c in "ˈˌ": mark = c
            elif c in VOW and mark: r += mark + c; mark = ""
            else: r += c
        for a, b in [("oʊ", "O"), ("eɪ", "A"), ("aɪ", "I"), ("aʊ", "W"), ("ɔɪ", "Y"), ("dʒ", "ʤ"), ("tʃ", "ʧ"), ("ɝ", "ɜɹ"), ("ɚ", "əɹ"), ("r", "ɹ")]: r = r.replace(a, b)
        r = re.sub(r"(?<=[AIOWYiuɪɛæɑɔʌəɹ])t(?=[əɪi])(?!ən)", "T", r)
        tail = re.search(r"[,.!?;:]+$", t)
        out.append(r + (tail.group(0)[0] if tail else ""))
    return " ".join(out)

sent = dict(l.rstrip("\n").split("|", 1) for l in open("data/ipa_cau.txt", encoding="utf8"))
phr = {}
for l in open("data/phrases.txt", encoding="utf8"):
    f = l.rstrip("\n").split("|")
    if len(f) > 5: phr[f[0]] = f
print("mau", list(phr.values())[0], len(phr))
ph_ipa = dict(l.rstrip("\n").split("|", 1) for l in open("data/ipa.txt", encoding="utf8"))
def example(i):
    f = phr[i]
    n = len(sent[i].split(" "))
    c = [x for x in f if re.search(r"[.!?]$", x) and x.isascii() and len(x.split()) in (n, n - 1)]
    return c[0] if c else None
ids = [i for i in sent if i in phr and example(i)][::23][:50]
print(len(ids), "câu")
try:
    if "so" not in __import__("sys").argv: raise Exception("bỏ qua")
    from misaki import en
    g2p = en.G2P(trf=False, british=False, fallback=None)
    for i in ids[:25]:
        print("APP   ", convert(sent[i], example(i))); print("MISAKI", g2p(example(i))[0])
except Exception as e: print("misaki", e)

if "so" in __import__("sys").argv: raise SystemExit

def run(s, ph, v, speed=1.0):
    ids = [vocab[c] for c in ph if c in vocab]
    miss = {c for c in ph if c not in vocab}
    if miss: print("thiếu", miss)
    t = time.time()
    a = s.run(None, {"input_ids": np.array([[0, *ids, 0]], dtype=np.int64), "style": style[v][len(ids)], "speed": np.array([speed], dtype=np.float32)})[0]
    return a.reshape(-1).astype(np.float32), time.time() - t

import sys
if "mau" in sys.argv:
    get(f"{H}{R}/resolve/main/onnx/model_fp16.onnx", "model_fp16.onnx")
    s = ort.InferenceSession("model_fp16.onnx", providers=["CPUExecutionProvider"])
    gap = np.zeros(14400, np.float32)
    say = [("sˈɛlf dˈɛpɹəkˌATɪŋ.", None), ("hi jˈuzd sˈɛlf dˈɛpɹəkˌATɪŋ hjˈumɚ".replace("ɚ", "əɹ") + " tə hˈændəl ði ˈɔkwəɹd sˌɪʧuˈAʃən.", None)]
    say += [(convert(ph_ipa["v67"], phr["v67"][4]) + ".", None), (convert(sent["v67"], example("v67")), None), (convert(sent["v01"], example("v01")), None)]
    for v, name in [("af_heart", "giong-nu"), ("am_michael", "giong-nam")]:
        parts = []
        for p, _ in say: print(v, p); parts += [run(s, p, v)[0], gap]
        sf.write(f"out/{name}.wav", np.concatenate(parts), 24000)
    raise SystemExit
from faster_whisper import WhisperModel
asr = WhisperModel("small.en", compute_type="int8")
norm = lambda s: re.sub(r"[^a-z' ]", " ", s.lower().replace("-", " ")).split()
def wer(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        p, d[0] = d[0], i
        for j, y in enumerate(b, 1): p, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, p + (x != y))
    return d[-1]
import scipy.signal as sg
def res(a): return sg.resample_poly(a, 2, 3).astype(np.float32)
import sys, subprocess, pickle
def test(f, level):
    p = os.path.basename(f)
    get(f"{H}{R}/resolve/main/{f}", p)
    o = ort.SessionOptions(); o.intra_op_num_threads = 2
    o.graph_optimization_level = getattr(ort.GraphOptimizationLevel, level)
    s = ort.InferenceSession(p, o, providers=["CPUExecutionProvider"])
    ref = pickle.load(open("ref.pkl", "rb")) if os.path.exists("ref.pkl") else {}
    audio = work = err = n = 0; diff = []; parts = []
    for i in ids[:20]:
        t = example(i); a, w = run(s, convert(sent[i], t), "af_heart"); audio += len(a) / 24000; work += w
        err += wer(norm(t), norm(" ".join(x.text for x in asr.transcribe(res(a), language="en")[0]))); n += len(norm(t))
        S = np.log(np.abs(sg.stft(a, nperseg=1024)[2]) + 1e-4)
        if p == "model.onnx": ref[i] = S
        else: m = min(S.shape[1], ref[i].shape[1]); diff.append((np.abs(S[:, :m] - ref[i][:, :m]).mean(), S.shape[1] - ref[i].shape[1]))
        if len(parts) < 4: parts += [a, np.zeros(12000, np.float32)]
    if p == "model.onnx": pickle.dump(ref, open("ref.pkl", "wb"))
    sf.write("out/ban-" + p[:-5] + ".wav", np.concatenate(parts), 24000)
    import resource
    print("KQ", p, level, "RTF %.2f" % (work / audio), "sai từ %.1f%%" % (100 * err / n), "lệch phổ", np.mean(diff, axis=0) if diff else "gốc", "RAM MB", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss // 1024)
if len(sys.argv) > 2: test(sys.argv[1], sys.argv[2]); raise SystemExit
for f in ["model.onnx", "model_fp16.onnx", "model_quantized.onnx", "model_q8f16.onnx", "model_uint8f16.onnx"]:
    for level in ["ORT_ENABLE_ALL", "ORT_ENABLE_EXTENDED", "ORT_ENABLE_BASIC", "ORT_DISABLE_ALL"]:
        r = subprocess.run([sys.executable, "thu.py", "onnx/" + f, level], capture_output=True, text=True)
        k = [l for l in r.stdout.splitlines() if l.startswith("KQ")]
        print(k[0] if k else (f, level, "hỏng", r.returncode, r.stderr[-200:]), flush=True)
        if k: break
s = ort.InferenceSession("model.onnx", providers=["CPUExecutionProvider"])
for v in VOICES:
    err = n = 0; parts = []
    for i in ids[20:40]:
        t = example(i); a, _ = run(s, convert(sent[i], t), v)
        err += wer(norm(t), norm(" ".join(x.text for x in asr.transcribe(res(a), language="en")[0]))); n += len(norm(t))
        if len(parts) < 4: parts += [a, np.zeros(12000, np.float32)]
    print(v, "sai từ %.1f%%" % (100 * err / n))
    sf.write(f"out/{v}.wav", np.concatenate(parts), 24000)
one = []
for i in ["v01", "v03", "t110", "m01", "v67"]:
    if i in ph_ipa:
        a, _ = run(s, convert(ph_ipa[i], ""), "af_heart"); one += [a, np.zeros(12000, np.float32)]
        print(i, ph_ipa[i], "%.2f giây" % (len(a) / 24000), " ".join(x.text for x in asr.transcribe(res(a), language="en")[0]))
sf.write("out/cum-ngan.wav", np.concatenate(one), 24000)
