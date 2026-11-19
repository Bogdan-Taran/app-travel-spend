#!/usr/bin/env python3
"""Local static preview + same-origin proxy to TravelSpend API. Standard library only."""
import argparse
import http.server
import urllib.request
import urllib.error
import ssl
from pathlib import Path

UPSTREAM = 'https://apitravelspend.maket-taran.tech'
SSL_CONTEXT = ssl.create_default_context(cafile='/etc/ssl/cert.pem' if Path('/etc/ssl/cert.pem').exists() else None)
class Preview(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(Path(__file__).resolve().parents[1] / 'build/web'), **kwargs)
    def handle_request(self):
        if not self.path.startswith('/api/v1/'):
            if self.command == 'GET': return super().do_GET()
            if self.command == 'HEAD': return super().do_HEAD()
            return self.send_error(404)
        headers = {key: value for key, value in self.headers.items() if key.lower() in {'authorization', 'content-type', 'accept', 'idempotency-key'}}
        length = int(self.headers.get('Content-Length', 0))
        if length > 2_000_000: return self.send_error(413)
        body = self.rfile.read(length) if length else None
        request = urllib.request.Request(UPSTREAM + self.path, data=body, headers=headers, method=self.command)
        try:
            response = urllib.request.urlopen(request, timeout=40, context=SSL_CONTEXT)
        except urllib.error.HTTPError as error:
            response = error
        except (OSError, urllib.error.URLError):
            return self.send_error(502, 'TravelSpend API is temporarily unavailable')
        with response:
            self.send_response(response.status)
            self.send_header('Content-Type', response.headers.get('Content-Type', 'application/json'))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(response.read())
    do_GET = do_HEAD = do_POST = do_PATCH = do_DELETE = handle_request
    def log_message(self, format, *args):
        # Never log tokens, payloads or query strings.
        return

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--port', type=int, default=8765)
    args = parser.parse_args()
    print(f'TravelSpend: http://localhost:{args.port}', flush=True)
    http.server.ThreadingHTTPServer(('127.0.0.1', args.port), Preview).serve_forever()
