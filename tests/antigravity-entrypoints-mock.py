"""Loopback-only synthetic gateway for the actual Windows helper entrypoint test."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1])
keys = {"sk-fake-ui-entry": "ui", "sk-fake-web-entry": "web", "sk-fake-command-entry": "command"}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        token = self.headers.get("Authorization", "")
        route = keys.get(token.removeprefix("Bearer ")) if token.startswith("Bearer ") else None
        with (out / 'mock-requests.jsonl').open('a', encoding='utf-8') as record:
            record.write(json.dumps({"method": "GET", "path": self.path, "fixture": route, "accepted": bool(route)}) + '\n')
        if self.path != '/v1beta/models' or not route:
            self.send_error(401)
            return
        body = json.dumps({"models": [{"name": "models/gemini-3.8-flash", "supportedGenerationMethods": ["generateContent", "streamGenerateContent"]}]}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

server = ThreadingHTTPServer(('127.0.0.1', 19481), Handler)
(out / 'server-ready').write_text('ready')
server.serve_forever()
