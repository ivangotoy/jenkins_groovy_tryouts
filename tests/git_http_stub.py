"""Minimal Git HTTP server for t_checkout_token.sh.

Usage: git_http_stub.py <port> <redirect base URL or ->
With a URL it answers every request with a redirect to that base. With "-" it
serves a dumb-protocol ref list and logs, per request path, whether an
Authorization header arrived.
"""
import http.server
import sys

port, target = int(sys.argv[1]), sys.argv[2]


class Handler(http.server.BaseHTTPRequestHandler):
    def handle_any(self):
        if target != "-":
            self.send_response(302)
            self.send_header("Location", target + self.path)
            self.end_headers()
            return
        print("request", self.command, self.path.split("?")[0], "Authorization:",
              "yes" if self.headers.get("Authorization") else "no", flush=True)
        if self.path.startswith("/repo.git/info/refs"):
            body = b"1111111111111111111111111111111111111111\trefs/heads/main\n"
        elif self.path == "/repo.git/HEAD":
            body = b"ref: refs/heads/main\n"
        else:
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(body)

    do_GET = do_POST = handle_any

    def log_message(self, *args):
        pass


http.server.HTTPServer(("127.0.0.1", port), Handler).serve_forever()
