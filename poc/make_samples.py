"""Siapkan aset benchmark: model TFLite, foto uji, dan acuan face-api.js (lewat Chrome headless).
Pakai: python3 -I poc/make_samples.py FOTO.jpg [FOTO2.jpg ...]"""
import json
import shutil
import subprocess
import sys
import tempfile
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ASSETS = ROOT.parent / 'assets/face_api'
BENCH = ROOT / 'bench/assets'
photos = [Path(p) for p in sys.argv[1:]]
if not photos:
    sys.exit('Beri minimal satu foto')
done = threading.Event()
result = {}


class Handler(SimpleHTTPRequestHandler):
    def do_POST(self):
        result.update(json.loads(self.rfile.read(int(self.headers['Content-Length']))))
        self.send_response(204)
        self.end_headers()
        done.set()

    def log_message(self, *args):
        pass


with tempfile.TemporaryDirectory() as tmp:
    site = Path(tmp) / 'site'
    shutil.copytree(ASSETS / 'models', site / 'models')
    shutil.copy(ASSETS / 'face-api.min.js', site)
    shutil.copy(ROOT / 'sample_ref.html', site)
    (site / 'photos').mkdir()
    for p in photos:
        shutil.copy(p, site / 'photos' / p.name)
    (site / 'list.json').write_text(json.dumps([p.name for p in photos]))
    server = ThreadingHTTPServer(('127.0.0.1', 0), partial(Handler, directory=str(site)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    chrome = subprocess.Popen(
        ['google-chrome', '--headless=new', f'--user-data-dir={tmp}/profile', '--no-first-run',
         '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--remote-debugging-port=0',
         f'http://127.0.0.1:{server.server_port}/sample_ref.html'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ok = done.wait(600)
    chrome.terminate()
    chrome.wait()
    server.shutdown()

if not ok or 'error' in result:
    sys.exit(f"Gagal membuat acuan: {result.get('error', 'waktu habis')}")

samples = BENCH / 'samples'
shutil.rmtree(samples, ignore_errors=True)
samples.mkdir(parents=True)
for p in photos:
    if p.name not in result:
        print('Tidak ada wajah menurut face-api.js:', p.name)
        continue
    shutil.copy(p, samples / p.name)
    (samples / f'{p.name}.json').write_text(json.dumps(result[p.name]))
    print('OK', p.name)
for model in ('recognition.tflite', 'landmark68.tflite'):
    shutil.copy(ROOT / model, BENCH / model)
