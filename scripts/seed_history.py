"""Tạo 7 ngày lịch sử giả (mỗi phút một dòng) để thử biểu đồ tuần trên máy build."""
import json
import math
import os
import time

folder = os.path.expanduser("~/Library/Application Support/StudioMonitor")
os.makedirs(folder, exist_ok=True)
now = int(time.time() // 60 * 60)
with open(os.path.join(folder, "history.jsonl"), "w") as out:
    for k in range(7 * 24 * 60, 0, -1):
        wave = 0.5 + 0.5 * math.sin(k / 90)
        out.write(json.dumps({"t": now - k * 60, "c": 0.1 + 0.5 * wave, "m": 0.5 + 0.2 * wave}) + "\n")
print("đã tạo 7 ngày lịch sử")
