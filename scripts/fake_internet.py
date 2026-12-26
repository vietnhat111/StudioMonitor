"""Máy chủ TCP tối giản làm "Internet" giả khi thử lúc mất mạng: chỉ nhận kết nối rồi đóng.
Không dùng http.server vì lúc khởi động nó tra tên miền, có khi mất nửa phút."""
import socket
import sys
import time

server = socket.socket()
server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.bind(("127.0.0.1", int(sys.argv[1])))
server.listen(16)
print(f"MẠNG GIẢ bật lúc {time.time():.1f}", flush=True)
while True:
    server.accept()[0].close()
