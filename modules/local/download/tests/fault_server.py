#!/usr/bin/env python3
"""HTTP server for the DOWNLOAD module tests that injects faults by URL path.

    python3 fault_server.py --state-dir DIR --payload FILE [--idle-timeout 120]

Binds 127.0.0.1 on a free port and writes it to DIR/port. Every request is appended to
DIR/requests.jsonl as {"path", "range", "status"}. GET /<mode>/<name> serves FILE (any name):

  flaky       request 1 per path: 200 with the full Content-Length, half the body, then a TCP
              reset; request 2: 503; request 3: 421; later: the file (Range requests get 206)
  always503   503 Service Unavailable on every request
  missing     404 Not Found
  short       200 with the full Content-Length but half the body, then a clean close
  ok          the file

GET /_shutdown stops the server. It also stops itself after --idle-timeout seconds without a
request, so a test that fails before calling /_shutdown leaves nothing running.
"""

import argparse
import json
import os
import socket
import struct
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--state-dir", required=True)
    p.add_argument("--payload", required=True)
    p.add_argument("--idle-timeout", type=float, default=120)
    a = p.parse_args()
    os.makedirs(a.state_dir, exist_ok=True)
    with open(a.payload, "rb") as fh:
        payload = fh.read()
    counts = {}
    lock = threading.Lock()
    last = [time.monotonic()]
    log_path = os.path.join(a.state_dir, "requests.jsonl")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):  # quiet
            pass

        def record(self, status):
            with open(log_path, "a") as fh:
                fh.write(json.dumps({"path": self.path, "range": self.headers.get("Range"), "status": status}) + "\n")

        def status_only(self, code):
            self.record(code)
            body = f"{code}\n".encode()
            self.send_response(code)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)

        def head_full(self, status, start=0):
            self.send_response(status)
            self.send_header("Content-Length", str(len(payload) - start))
            self.send_header("Accept-Ranges", "bytes")
            if status == 206:
                self.send_header("Content-Range", f"bytes {start}-{len(payload) - 1}/{len(payload)}")
            self.send_header("Connection", "close")
            self.end_headers()

        def serve(self):
            rng = self.headers.get("Range")
            if rng and rng.startswith("bytes=") and rng.endswith("-"):
                start = int(rng[6:-1])
                self.record(206)
                self.head_full(206, start)
                self.wfile.write(payload[start:])
            else:
                self.record(200)
                self.head_full(200)
                self.wfile.write(payload)

        def do_GET(self):
            last[0] = time.monotonic()
            if self.path == "/_shutdown":  # not recorded in requests.jsonl
                body = b"bye\n"
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                threading.Thread(target=self.server.shutdown, daemon=True).start()
                return
            mode = self.path.strip("/").split("/")[0]
            with lock:
                n = counts[self.path] = counts.get(self.path, 0) + 1
            half = len(payload) // 2
            if mode == "flaky" and n == 1:
                self.record("reset")
                self.head_full(200)
                self.wfile.write(payload[:half])
                self.wfile.flush()
                time.sleep(0.5)  # let the client read the first half before the reset
                self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
                self.connection.close()
                self.close_connection = True
            elif mode == "flaky" and n == 2:
                self.status_only(503)
            elif mode == "flaky" and n == 3:
                self.status_only(421)
            elif mode == "always503":
                self.status_only(503)
            elif mode == "missing":
                self.status_only(404)
            elif mode == "short":
                self.record("short")
                self.head_full(200)
                self.wfile.write(payload[:half])
                self.close_connection = True
            elif mode in ("flaky", "ok"):
                self.serve()
            else:
                self.status_only(400)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True

    def watchdog():
        while time.monotonic() - last[0] < a.idle_timeout:
            time.sleep(1)
        server.shutdown()

    threading.Thread(target=watchdog, daemon=True).start()
    tmp = os.path.join(a.state_dir, "port.tmp")
    with open(tmp, "w") as fh:
        fh.write(str(server.server_address[1]))
    os.replace(tmp, os.path.join(a.state_dir, "port"))
    server.serve_forever()


if __name__ == "__main__":
    main()
