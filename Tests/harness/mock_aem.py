# Minimal AEM mock: Felix bundles JSON, shutdown, DavEx check/enable. Logs requests as JSON lines.
import json, sys, base64
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
port, log = int(sys.argv[1]), sys.argv[2]
state = {"bundles": "Bundle information: 10 bundles in total - all 10 bundles active.", "davex": 404, "auth": True}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def rec(self, body=b""):
        with open(log, "a") as f:
            f.write(json.dumps({"m": self.command, "p": self.path, "auth": self.headers.get("Authorization"),
                                "ct": self.headers.get("Content-Type"), "body": body.decode()}) + "\n")
    def send(self, code, body=b""):
        self.send_response(code); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def authed(self):
        return self.headers.get("Authorization") == "Basic " + base64.b64encode(b"admin:secret").decode()
    def do_GET(self):
        self.rec()
        p = self.path
        if p.startswith("/__set?"):           # test control
            k, v = p[7:].split("=", 1); state[k] = int(v) if v.isdigit() else v.replace("+", " ")
            return self.send(200)
        if not self.authed(): return self.send(401)
        if p.endswith("/system/console/bundles/.json"):
            if state["bundles"] == "garbage": return self.send(200, b"<html>")
            return self.send(200, json.dumps({"status": state["bundles"]}).encode())
        if p.endswith("/crx/server/crx.default/jcr:root/.1.json"):
            return self.send(state["davex"], b"{}")
        self.send(404)
    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        self.rec(self.rfile.read(n))
        if not self.authed(): return self.send(401)
        if "SlingDavExServlet" in self.path: state["davex"] = 200; return self.send(201)
        if "/system/console/vmstat" in self.path: return self.send(200)
        self.send(404)
ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
