"""Soát chữ hiển thị: watt phải gọi là công suất, Wh/kWh là điện năng, và không dùng lại từ đã bỏ."""
import glob
import re
import sys

BANNED = ["hợp nhất", "chạy ngầm", "giảm tốc", "bộ nhớ ảo", "trước mặt", "bộ chia"]
errors = []
for path in glob.glob("Sources/**/*.swift", recursive=True):
    for number, line in enumerate(open(path, encoding="utf-8"), 1):
        code = re.split(r"(?:^|\s)//", line)[0]
        texts = " ".join(re.findall(r'"([^"]*)"', code)).lower()
        errors += [f"{path}:{number}: từ đã bỏ '{word}'" for word in BANNED if word in texts]
        if "điện năng" in texts and re.search(r"atts\(", code) and "kWh" not in code:
            errors.append(f"{path}:{number}: số watt phải ghi là công suất")
        if "công suất" in texts and "EnergyEstimate.format" in code:
            errors.append(f"{path}:{number}: số Wh phải ghi là điện năng")
print("\n".join(errors) or "Chữ hiển thị: đạt")
sys.exit(bool(errors))
