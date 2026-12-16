"""Bandingkan recognition.tflite dengan acuan face-api.js. Pakai: verify.py FILE.ref.json ..."""
import json
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf

MEAN = np.array([122.782, 117.001, 104.298], np.float32)

if len(sys.argv) < 2:
    sys.exit('Beri minimal satu file .ref.json')

m = tf.lite.Interpreter(str(Path(__file__).resolve().parent / 'recognition.tflite'))
m.allocate_tensors()
i, o = m.get_input_details()[0]['index'], m.get_output_details()[0]['index']

worst = 0.0
for f in sys.argv[1:]:
    d = json.loads(Path(f).read_text())
    x = (np.array(d['input'], np.float32).reshape(1, 150, 150, 3) - MEAN) / 256
    m.set_tensor(i, x)
    m.invoke()
    dist = float(np.linalg.norm(m.get_tensor(o)[0] - np.array(d['descriptor'])))
    worst = max(worst, dist)
    print(f'{dist:.6f}  {Path(f).name}')
print('LULUS' if worst < 0.01 else 'GAGAL', f'(jarak terbesar {worst:.6f})')
