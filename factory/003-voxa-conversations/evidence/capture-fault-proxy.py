"""Local pass-through proxy for screenshot capture: 127.0.0.1:8091 -> 127.0.0.1:8080.
Mode is read from mode.txt next to this file on every request:
  pass | hang-all | fail-all | hang-list | fail-list | hang-more | fail-more | empty-list
'hang' waits until the mode changes (max 120 s), then forwards. 'fail' drops the connection.
'empty-list' forwards, then answers the first list page as a new account's: no items, no next page."""
import os, sys, time, urllib.request, urllib.error
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
HERE = os.path.dirname(os.path.abspath(__file__))
UP = 'http://127.0.0.1:8080'
def mode():
    try:
        with open(os.path.join(HERE, 'mode.txt')) as f: return f.read().strip()
    except OSError: return 'pass'
def hit(m, method, path):
    u = urlparse(path)
    is_list = method == 'GET' and u.path == '/api/v1/conversations'
    page = int(parse_qs(u.query).get('page', ['0'])[0]) if is_list else -1
    if m.endswith('-all'): return True
    if m.endswith('-list'): return is_list and page == 0
    if m.endswith('-more'): return is_list and page >= 1
    return False
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _go(self):
        m = mode()
        if m != 'pass' and hit(m, self.command, self.path):
            if m.startswith('fail'):
                # Drop the connection without an answer: what the app sees when the network is gone.
                self.close_connection = True
                import socket; self.connection.shutdown(socket.SHUT_RDWR); return
            if m.startswith('hang'):
                t0 = time.time()
                while mode() == m and time.time() - t0 < 120: time.sleep(0.25)
        empty = m == 'empty-list' and hit(m, self.command, self.path)
        n = int(self.headers.get('Content-Length') or 0)
        data = self.rfile.read(n) if n else None
        req = urllib.request.Request(UP + self.path, data=data, method=self.command)
        for k, v in self.headers.items():
            if k.lower() not in ('host', 'content-length', 'connection', 'accept-encoding'): req.add_header(k, v)
        try:
            r = urllib.request.urlopen(req, timeout=60); status, hdrs, body = r.status, r.headers, r.read()
        except urllib.error.HTTPError as e:
            status, hdrs, body = e.code, e.headers, e.read()
        if empty and status == 200:
            import json; j = json.loads(body); j['items'] = []; j['hasNext'] = False; body = json.dumps(j).encode()
        self.send_response(status)
        for k, v in hdrs.items():
            if k.lower() not in ('transfer-encoding', 'connection', 'content-length'): self.send_header(k, v)
        self.send_header('Content-Length', str(len(body))); self.end_headers()
        if body: self.wfile.write(body)
    do_GET = do_POST = do_PATCH = do_DELETE = do_PUT = _go
ThreadingHTTPServer(('127.0.0.1', 8091), H).serve_forever()
