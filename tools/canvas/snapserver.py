import http.server, os, sys, re
OUT = sys.argv[1]
class H(http.server.BaseHTTPRequestHandler):
    def cors(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Headers', '*')
        self.send_header('Access-Control-Allow-Private-Network', 'true')
    def do_OPTIONS(self):
        self.send_response(204); self.cors(); self.end_headers()
    def do_POST(self):
        name = re.sub(r'[^A-Za-z0-9_-]', '', self.path.strip('/'))
        n = int(self.headers.get('Content-Length', 0))
        open(os.path.join(OUT, name + '.html'), 'wb').write(self.rfile.read(n))
        self.send_response(200); self.cors(); self.end_headers(); self.wfile.write(b'ok')
    def do_GET(self):
        f = os.path.join(sys.argv[2], os.path.basename(self.path.split('?')[0]) or 'app.html')
        if not os.path.isfile(f): self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header('Content-Type','text/html; charset=utf-8'); self.cors(); self.end_headers()
        self.wfile.write(open(f,'rb').read())
    def log_message(self, *a): pass
http.server.HTTPServer(('127.0.0.1', int(sys.argv[3]) if len(sys.argv) > 3 else 8765), H).serve_forever()
