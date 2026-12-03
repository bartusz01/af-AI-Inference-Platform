"""An in-process fake SSE server. The request's `model` field selects its behaviour."""

import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import pytest


class FakeHandler(BaseHTTPRequestHandler):
    # HTTP/1.0 (the default): closing the connection ends the stream

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.seen.append(
            {"path": self.path, "auth": self.headers["Authorization"], "body": body}
        )
        mode = body["model"]
        if mode == "http500":
            self.send_response(500)
            self.end_headers()
            # echoes the header, to prove that error bodies are not stored
            self.wfile.write(self.headers["Authorization"].encode())
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        self._event({"choices": [{"delta": {"role": "assistant"}}]})
        for word in ("one ", "two ", "three"):
            self._event({"choices": [{"delta": {"content": word}}]})
        if mode == "truncated":
            return
        if mode != "nousage":
            self._event({"choices": [], "usage": {"completion_tokens": 5}})
        self.wfile.write(b"data: [DONE]\n\n")

    def _event(self, event):
        self.wfile.write(f"data: {json.dumps(event)}\n\n".encode())
        self.wfile.flush()

    def log_message(self, *args):
        pass


@pytest.fixture
def server():
    httpd = ThreadingHTTPServer(("127.0.0.1", 0), FakeHandler)
    httpd.seen = []
    httpd.url = f"http://127.0.0.1:{httpd.server_address[1]}"
    thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    thread.start()
    yield httpd
    httpd.shutdown()
    httpd.server_close()
    thread.join()
