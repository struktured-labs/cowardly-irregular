#!/usr/bin/env python3
"""COOP/COEP static server for the Godot 4 web build (SharedArrayBuffer
needs cross-origin isolation — a plain http.server can't boot the engine).
Usage: python3 tools/web_smoke_server.py [port] [dir]
Port 0 lets the OS pick a free one. With WEB_SMOKE_PORT_FILE set, the port actually bound is
written there (atomically) only AFTER the bind succeeds, so a caller can prove the listener is
THIS process and not another server already holding the port (2026-12-11: 8474-8477 were
held by other servers on this box, and a smoke whose own server died on EADDRINUSE still
reached a page and tested someone else's build)."""
import http.server, functools, os, sys

class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()
    def log_message(self, *a):
        pass

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8371
    directory = sys.argv[2] if len(sys.argv) > 2 else "builds/web"
    handler = functools.partial(Handler, directory=directory)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)
    port_file = os.environ.get("WEB_SMOKE_PORT_FILE")
    if port_file:
        with open(port_file + ".part", "w") as f:
            f.write("%d\n" % server.server_address[1])
        os.replace(port_file + ".part", port_file)
    server.serve_forever()
