from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import gzip
from pathlib import Path

class Game(SimpleHTTPRequestHandler):
    def __init__(self,*args,**kwargs):
        super().__init__(*args,directory="web",**kwargs)

    def send_head(self):
        if self.path == "/index.wasm" and "gzip" in self.headers.get("Accept-Encoding",""):
            self.send_response(200)
            self.send_header("Content-Type","application/wasm")
            self.send_header("Content-Encoding","gzip")
            self.send_header("Content-Length",str(len(data)))
            self.send_header("Vary","Accept-Encoding")
            self.end_headers()
            import io
            return io.BytesIO(data)
        return super().send_head()

data = gzip.compress(Path("web/index.wasm").read_bytes(),compresslevel=4)
ThreadingHTTPServer(("0.0.0.0",3000),Game).serve_forever()
