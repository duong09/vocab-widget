"""Học thang điểm trên phần train rồi báo độ chính xác trên phần test. Hai phần không chung người nói.

Chạy: python fit.py <thư mục đặc trưng> <thư mục kết quả>
"""

import json
import pickle
import sys
from pathlib import Path

import numpy as np
from scipy.stats import pearsonr
from sklearn.linear_model import Ridge
from sklearn.metrics import roc_auc_score
from sklearn.neural_network import MLPRegressor

feats, out = Path(sys.argv[1]), Path(sys.argv[2])
log = open(out / "ket-qua.txt", "w", encoding="utf-8")


def say(*a):
    print(*a, flush=True)
    print(*a, file=log, flush=True)


data = pickle.load(open(feats / "dac-trung.pkl", "rb"))
train, test = data["train"], data["test"]
flat = lambda items, k: np.concatenate([i[k] for i in items])
real = lambda items: [i for i in items if i["swap"] < 0]
xtr, etr, ptr, ytr = (flat(train, k) for k in ("x", "emb", "phones", "human"))
etr = etr.astype(np.float32)
# Âm của từ bị tráo: coi là sai hẳn, nhưng nhẹ ký vì có âm trùng tình cờ.
ytr = np.where(ytr < 0, 0.0, ytr)
mean, std, emean = xtr.mean(0), xtr.std(0) + 1e-6, etr.mean(0)
sample = np.random.default_rng(0).choice(len(etr), 40000, replace=False)
_, _, vt = np.linalg.svd(etr[sample] - emean, full_matrices=False)
say(f"Âm để học: {len(ytr)}, câu để kiểm: {len(real(test))}")


def make(dims, only_real):
    basis = vt[:dims]
    scale = ((etr[sample] - emean) @ basis.T).std(0) + 1e-6 if dims else np.zeros(0)

    def inputs(x, e, p):
        parts = [(x - mean) / std, np.eye(39, dtype=np.float32)[p]]
        if dims:
            parts.append((e.astype(np.float32) - emean) @ basis.T / scale)
        return np.concatenate(parts, 1).astype(np.float32)

    keep = flat(train, "human") >= 0 if only_real else np.ones(len(ytr), bool)
    net = MLPRegressor(hidden_layer_sizes=(32, 16), alpha=1e-3, early_stopping=True, random_state=0, batch_size=512)
    net.fit(inputs(xtr, etr, ptr)[keep], ytr[keep])
    guess = lambda items: [net.predict(inputs(i["x"], i["emb"], i["phones"])) for i in items]
    return net, guess, basis, scale


def windows(items, guesses, size):
    """Cắt câu thành cụm `size` từ. Cột: ba đặc trưng cụm, tuổi, điểm người trung bình, từ thấp nhất, có từ bị tráo."""
    rows = []
    for i, g in zip(items, guesses):
        w = i["words"]
        for k in range(0, len(w) - size + 1, size):
            part = w[k : k + size]
            swapped = k <= i["swap"] < k + size
            if i["swap"] >= 0 and not swapped:
                continue
            a, b = part[0][0], part[-1][1]
            marks = [p[2] for p in part]
            low = np.sort(g[a:b])[: max(1, (b - a) // 4)].mean()
            rows.append([g[a:b].mean(), low, min(g[x:y].mean() for x, y, _, _ in part), i["age"], np.mean(marks), min(marks), swapped])
    return np.array(rows, float)


best = None
for dims in (0, 16, 48):
    for only_real in (True, False):
        net, guess, basis, scale = make(dims, only_real)
        gtr, gte = guess(train), guess(test)
        t = real(test)
        y = flat(t, "human")
        g = np.concatenate([a for a, i in zip(gte, test) if i["swap"] < 0])
        name = f"{dims} chiều ẩn, {'chỉ âm thật' if only_real else 'thêm từ tráo'}"
        say(f"\n== {name}: từng âm AUC {roc_auc_score(y < 1.5, -g):.3f}, tương quan {pearsonr(g, y)[0]:.3f}")
        a = np.concatenate([windows(train, gtr, n) for n in (2, 3, 4)])
        b = np.concatenate([windows(test, gte, n) for n in (2, 3, 4)])
        fit = Ridge(1.0).fit(a[:, :3], a[:, 4])
        pa, pb = fit.predict(a[:, :3]), fit.predict(b[:, :3])
        ok = b[:, 6] == 0
        for label, who in (("mọi người", b[:, 3] > 0), ("người lớn", b[:, 3] >= 16)):
            say(f"cụm, {label}: tương quan với điểm chuyên gia {pearsonr(pb[ok & who], b[ok & who, 4])[0]:.3f}")
        # Tốt: mọi từ từ 8 điểm. Kém: có từ dưới 6 điểm. Ở giữa thì chuyên gia cũng lưỡng lự.
        good, poor, wrong = (lambda r: r[:, 5] >= 8), (lambda r: (r[:, 6] == 0) & (r[:, 5] < 6)), (lambda r: r[:, 6] == 1)
        for keep in (0.95, 0.9, 0.85, 0.8):
            cut = np.quantile(pa[good(a)], 1 - keep)
            line = [f"ngưỡng {cut:.2f}"]
            for label, who in (("mọi người", b[:, 3] > 0), ("người lớn", b[:, 3] >= 16)):
                rate = lambda f: f"{(pb[f(b) & who] >= cut).mean():.0%} ({int((f(b) & who).sum())})"
                line.append(f"{label}: đọc tốt qua {rate(good)}, đọc kém qua {rate(poor)}, sai từ qua {rate(wrong)}")
            say(" | ".join(line))
        for cut in (0.6, 0.8, 1.0, 1.2, 1.4, 1.6):
            hit = g < cut
            say(f"  báo sai âm khi dưới {cut}: báo {hit.mean():.1%}, chuyên gia cũng trừ điểm {(y[hit] < 2).mean():.0%}, coi là sai {(y[hit] < 1.5).mean():.0%}, bắt được {hit[y < 1.5].mean():.0%} âm sai")
        json.dump(
            dict(mean=mean.tolist(), std=std.tolist(), emean=emean.tolist() if dims else [], basis=basis.tolist(), scale=scale.tolist(),
                 w=[c.tolist() for c in net.coefs_], b=[c.tolist() for c in net.intercepts_], phrase=fit.coef_.tolist() + [float(fit.intercept_)]),
            open(out / f"mang-{dims}-{int(only_real)}.json", "w"))
        q = [0.5, 1, 2, 5, 10, 25, 50, 75, 90]
        say("  phân vị điểm cụm đọc tốt:", np.round(np.percentile(pa[good(a)], q), 2), "kém:", np.round(np.percentile(pa[poor(a)], q), 2))
        say("  phân vị âm được 2 điểm:", np.round(np.percentile(g[y == 2], q), 2), "âm sai:", np.round(np.percentile(g[y < 1.5], q), 2))
log.close()
