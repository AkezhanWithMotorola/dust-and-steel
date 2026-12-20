# Stand-in for GitHub's releases API for tools/update_test.gd: a release list and a slowly streamed fake APK.
# Run: python3 tools/update_server.py 8765 (port)
import hashlib, http.server, json, os, sys, time, zipfile, io
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
buf = io.BytesIO()
with zipfile.ZipFile(buf, "w") as z:
    z.writestr("AndroidManifest.xml", b"x" * 10)
    z.writestr("assets/blob.bin", os.urandom(3 * 1024 * 1024))
APK = buf.getvalue()
DIG = "sha256:" + hashlib.sha256(APK).hexdigest()
# an APK signed with the temporary public key (godot/signing-temp): "signed with another key" for the test
SIGNED = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "fixtures", "signed_temp.apk"), "rb").read()
SIG_DIG = "sha256:" + hashlib.sha256(SIGNED).hexdigest()
NOTES = "## Что нового\n### Добавлено\n- Новый боец **Водолей**\n- [Сплэш](https://x) с шариком\n### Исправлено\n- Захват у стены\n### Будет\n- Турнир\n"
def rel(v, path, digest, size=len(APK)):
    return {"tag_name": "v" + v, "draft": False, "prerelease": False, "html_url": "http://127.0.0.1/rel/" + v, "body": NOTES,
            "assets": [{"name": "dust-and-steel-%s.apk" % v, "size": size, "digest": digest,
                        "browser_download_url": "http://127.0.0.1:%d/%s" % (PORT, path)}]}
LISTS = {
    "/good": [rel("1.99.0", "apk", DIG), rel("1.0.0", "apk", "sha256:00")],
    "/bad": [rel("1.98.0", "apk", "sha256:" + "0" * 64)],
    "/conflict": [rel("1.97.0", "signed", SIG_DIG, len(SIGNED))],
}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path in LISTS:
            b = json.dumps(LISTS[self.path]).encode()
            self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
        elif self.path == "/apk":
            self.send_response(200); self.send_header("Content-Length", str(len(APK))); self.end_headers()
            for i in range(0, len(APK), 65536):   # about 1.3 MB/s: a few seconds of download
                self.wfile.write(APK[i:i + 65536]); time.sleep(.05)
        elif self.path == "/signed":
            self.send_response(200); self.send_header("Content-Length", str(len(SIGNED))); self.end_headers(); self.wfile.write(SIGNED)
        else:
            self.send_response(404); self.end_headers()
http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
