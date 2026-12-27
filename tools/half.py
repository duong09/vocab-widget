"""Cất trọng số của model ở 16 bit cho nhẹ một nửa, nhưng vẫn tính ở 32 bit.
Bản fp16 có sẵn tính cả bằng 16 bit, trên chip ARM có câu bị tràn số nên không đọc được."""
import sys
import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper

model = onnx.load(sys.argv[1])
g = model.graph
kept, casts = [], []
for t in g.initializer:
    a = numpy_helper.to_array(t) if t.data_type == TensorProto.FLOAT else None
    if a is None or a.size < 1024 or np.abs(a).max() > 65000:
        kept.append(t)
        continue
    kept.append(numpy_helper.from_array(a.astype(np.float16), t.name + "_16"))
    casts.append(helper.make_node("Cast", [t.name + "_16"], [t.name], name=t.name + "_32", to=TensorProto.FLOAT))
nodes = list(g.node)
del g.initializer[:], g.node[:]
g.initializer.extend(kept)
g.node.extend(casts + nodes)
onnx.save(model, sys.argv[2])
print(len(casts), "trọng số đổi sang 16 bit")
