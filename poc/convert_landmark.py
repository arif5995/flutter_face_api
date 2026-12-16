"""Bangun ulang FaceLandmark68Net face-api.js di TensorFlow, ekspor ke landmark68.tflite."""
import json
from pathlib import Path

import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parent
MODELS = ROOT.parent / 'assets/face_api/models'


def load_weights():
    group = json.loads((MODELS / 'face_landmark_68_model-weights_manifest.json').read_text())[0]
    raw = b''.join((MODELS / p).read_bytes() for p in group['paths'])
    weights, offset = {}, 0
    for w in group['weights']:
        q = w.get('quantization')
        dtype = np.dtype(q['dtype'] if q else w['dtype'])
        count = int(np.prod(w['shape']))
        a = np.frombuffer(raw, dtype, count, offset).astype(np.float32)
        offset += count * dtype.itemsize
        if q:
            a = a * q['scale'] + q['min']
        weights[w['name']] = tf.constant(a.reshape(w['shape']), tf.float32)
    assert offset == len(raw), 'ukuran bobot tidak cocok'
    return weights


W = load_weights()


def sep(x, name, stride=1):
    y = tf.nn.separable_conv2d(x, W[f'{name}/depthwise_filter'], W[f'{name}/pointwise_filter'],
                               [1, stride, stride, 1], 'SAME')
    return y + W[f'{name}/bias']


def dense_block(x, name, first=False):
    if first:
        a = tf.nn.conv2d(x, W[f'{name}/conv0/filters'], 2, 'SAME') + W[f'{name}/conv0/bias']
    else:
        a = sep(x, f'{name}/conv0', stride=2)
    a = tf.nn.relu(a)
    b = sep(a, f'{name}/conv1')
    c = sep(tf.nn.relu(a + b), f'{name}/conv2')
    d = sep(tf.nn.relu(a + (b + c)), f'{name}/conv3')
    return tf.nn.relu(a + (b + (c + d)))


@tf.function(input_signature=[tf.TensorSpec([1, 112, 112, 3], tf.float32)])
def forward(x):
    """x sudah dinormalisasi: (rgb - mean) / 255. Keluaran: x0,y0,...,x67,y67 dalam 0..1."""
    x = dense_block(x, 'dense0', first=True)
    for i in (1, 2, 3):
        x = dense_block(x, f'dense{i}')
    x = tf.nn.avg_pool2d(x, 7, 2, 'VALID')
    return tf.matmul(tf.reshape(x, [1, 256]), W['fc/weights']) + W['fc/bias']


converter = tf.lite.TFLiteConverter.from_concrete_functions([forward.get_concrete_function()])
(ROOT / 'landmark68.tflite').write_bytes(converter.convert())
print('OK ->', ROOT / 'landmark68.tflite')
