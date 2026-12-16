"""Bangun ulang FaceRecognitionNet face-api.js di TensorFlow, ekspor ke recognition.tflite."""
import json
from pathlib import Path

import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parent
MODELS = ROOT.parent / 'assets/face_api/models'


def load_weights():
    group = json.loads((MODELS / 'face_recognition_model-weights_manifest.json').read_text())[0]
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


def conv(x, name, stride=1, relu=True, padding='SAME'):
    x = tf.nn.conv2d(x, W[f'{name}/conv/filters'], stride, padding) + W[f'{name}/conv/bias']
    x = x * W[f'{name}/scale/weights'] + W[f'{name}/scale/biases']
    return tf.nn.relu(x) if relu else x


def residual(x, name):
    y = conv(x, f'{name}/conv1')
    y = conv(y, f'{name}/conv2', relu=False)
    return tf.nn.relu(y + x)


def residual_down(x, name):
    y = conv(x, f'{name}/conv1', stride=2, padding='VALID')
    y = conv(y, f'{name}/conv2', relu=False)
    pooled = tf.nn.avg_pool2d(x, 2, 2, 'VALID')
    # Samakan ukuran spasial dan jumlah channel dengan padding nol (seperti face-api.js).
    dh = pooled.shape[1] - y.shape[1]
    dw = pooled.shape[2] - y.shape[2]
    if dh or dw:
        y = tf.pad(y, [[0, 0], [0, dh], [0, dw], [0, 0]])
    dc = y.shape[3] - pooled.shape[3]
    if dc:
        pooled = tf.pad(pooled, [[0, 0], [0, 0], [0, 0], [0, dc]])
    return tf.nn.relu(pooled + y)


@tf.function(input_signature=[tf.TensorSpec([1, 150, 150, 3], tf.float32)])
def forward(x):
    """x sudah dinormalisasi: (rgb - mean) / 256."""
    x = conv(x, 'conv32_down', stride=2, padding='VALID')
    x = tf.nn.max_pool2d(x, 3, 2, 'VALID')
    for i in (1, 2, 3):
        x = residual(x, f'conv32_{i}')
    x = residual_down(x, 'conv64_down')
    for i in (1, 2, 3):
        x = residual(x, f'conv64_{i}')
    x = residual_down(x, 'conv128_down')
    for i in (1, 2):
        x = residual(x, f'conv128_{i}')
    x = residual_down(x, 'conv256_down')
    for i in (1, 2):
        x = residual(x, f'conv256_{i}')
    x = residual_down(x, 'conv256_down_out')
    return tf.matmul(tf.reduce_mean(x, axis=[1, 2]), W['fc'])


converter = tf.lite.TFLiteConverter.from_concrete_functions([forward.get_concrete_function()])
(ROOT / 'recognition.tflite').write_bytes(converter.convert())
print('OK ->', ROOT / 'recognition.tflite')
