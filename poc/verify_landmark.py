"""Bandingkan landmark68.tflite dengan face-api.js. Pakai: verify_landmark.py landmark.ref.json"""
import json
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf

MEAN = np.array([122.782, 117.001, 104.298], np.float32)

m = tf.lite.Interpreter(str(Path(__file__).resolve().parent / 'landmark68.tflite'))
m.allocate_tensors()
i, o = m.get_input_details()[0]['index'], m.get_output_details()[0]['index']

worst = 0.0
for case in json.loads(Path(sys.argv[1]).read_text()):
    x = (np.array(case['input'], np.float32).reshape(1, 112, 112, 3) - MEAN) / 255
    m.set_tensor(i, x)
    m.invoke()
    err = float(np.abs(m.get_tensor(o)[0] - np.array(case['output'])).max() * 112)
    worst = max(worst, err)
    print(f"{case['name']}: selisih terbesar {err:.5f} piksel")
print('LULUS' if worst < 0.1 else 'GAGAL')
