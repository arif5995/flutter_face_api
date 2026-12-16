"""Jalankan landmark_ref.html di Chrome headless. Pakai: make_landmark_ref.py FILE.ref.json KELUARAN.json"""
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
done = threading.Event()


class Handler(SimpleHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers['Content-Length']))
        Path(sys.argv[2]).write_bytes(body)
        self.send_response(204)
        self.end_headers()
        done.set()

    def log_message(self, *args):
        pass


with tempfile.TemporaryDirectory() as tmp:
    site = Path(tmp) / 'site'
    shutil.copytree(ASSETS / 'models', site / 'models')
    shutil.copy(ASSETS / 'face-api.min.js', site)
    shutil.copy(ROOT / 'landmark_ref.html', site)
    shutil.copy(sys.argv[1], site / 'face.ref.json')
    server = ThreadingHTTPServer(('127.0.0.1', 0), partial(Handler, directory=str(site)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    chrome = subprocess.Popen(
        ['google-chrome', '--headless=new', f'--user-data-dir={tmp}/profile', '--no-first-run',
         '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--remote-debugging-port=0',
         f'http://127.0.0.1:{server.server_port}/landmark_ref.html'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ok = done.wait(240)
    chrome.terminate()
    chrome.wait()
    server.shutdown()
sys.exit(0 if ok else 'Chrome tidak mengirim hasil dalam 240 detik')
