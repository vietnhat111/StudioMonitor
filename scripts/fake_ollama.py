"""Máy chủ Ollama giả cho CI: đủ hai lệnh mà app gọi, để kiểm app kết nối và tính tốc độ đúng (80 token / 2 giây = 40)."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def reply(self, body):
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.reply({"models": [{"name": "may-chu-gia:7b", "size": 4_700_000_000, "context_length": 4096,
                                "details": {"parameter_size": "7B", "quantization_level": "Q4_K_M"}}]})

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.reply({"done": True, "eval_count": 80, "eval_duration": 2_000_000_000})


HTTPServer(("127.0.0.1", 11434), Handler).serve_forever()
