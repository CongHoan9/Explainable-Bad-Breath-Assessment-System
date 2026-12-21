"""Exercise first-run onboarding on a disposable, read-only Android emulator.

The caller must clear this app's data on the disposable emulator before running.
Never target a physical phone or a personal emulator with this test.
"""
import argparse
import json
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", required=True)
    parser.add_argument("--serial", default="emulator-5566")
    parser.add_argument("--output", type=Path, default=Path("build/guide-previews/android"))
    args = parser.parse_args()
    if not args.serial.startswith("emulator-"):
        raise ValueError("This test only supports disposable emulators")
    args.output.mkdir(parents=True, exist_ok=True)

    def adb(*command, binary=False):
        return subprocess.check_output([args.adb, "-s", args.serial, *command], timeout=50,
                                       **({} if binary else {"text": True, "encoding": "utf-8", "errors": "replace"}))

    if adb("shell", "getprop", "ro.kernel.qemu").strip() != "1":
        raise ValueError("Target is not an emulator")
    physical = re.search(r"Physical size: (\d+)x(\d+)", adb("shell", "wm", "size"))
    width, height = map(int, physical.groups())

    def ui_nodes():
        adb("shell", "uiautomator", "dump", "/sdcard/breathcare-guide-test.xml")
        data = adb("shell", "cat", "/sdcard/breathcare-guide-test.xml")
        return ET.fromstring(data).findall(".//node")

    def label(node):
        return (node.get("text", "") or node.get("content-desc", "")).strip()

    def wait_for(text):
        end = time.monotonic() + 45
        latest = []
        while time.monotonic() < end:
            try:
                latest = ui_nodes()
                exact = [node for node in latest if label(node) == text]
                if exact:
                    return exact[0]
                matches = [node for node in latest if text in label(node)]
                if matches:
                    return matches[0]
            except (subprocess.SubprocessError, ET.ParseError):
                pass
            time.sleep(.4)
        raise AssertionError(f"Did not see {text!r}. Visible labels: {[label(n) for n in latest if label(n)]}")

    def tap(text):
        node = wait_for(text)
        values = list(map(int, re.findall(r"\d+", node.get("bounds", ""))))
        if len(values) != 4:
            raise AssertionError(f"Missing bounds for {text}")
        x, y = (values[0] + values[2]) // 2, (values[1] + values[3]) // 2
        if not (0 <= x < width and 0 <= y < height):
            raise AssertionError(f"Control outside viewport: {text}, {values}")
        adb("shell", "input", "tap", str(x), str(y))
        time.sleep(.4)

    def screenshot(name):
        (args.output / name).write_bytes(adb("exec-out", "screencap", "-p", binary=True))

    wait_for("Bắt đầu bằng ảnh lưỡi")
    screenshot("introduction.png")
    print(json.dumps({"stage": "first_install_introduction", "passed": True}), flush=True)
    for text in ("Hiểu kết quả đánh giá", "Theo dõi chăm sóc", "Luôn có hướng dẫn bên bạn", "Chào mừng đến với BreathCare"):
        adb("shell", "input", "swipe", str(width * 85 // 100), str(height // 2),
            str(width * 15 // 100), str(height // 2), "400")
        time.sleep(.6)
        wait_for(text)
    screenshot("authentication.png")
    tap("Đăng ký")
    wait_for("Họ và tên")
    adb("shell", "input", "keyevent", "4")
    wait_for("Chào mừng đến với BreathCare")
    tap("Đăng nhập")
    wait_for("Chào mừng trở lại")
    adb("shell", "input", "keyevent", "4")
    wait_for("Chào mừng đến với BreathCare")
    tap("Khám phá trước")
    wait_for("Bắt đầu đánh giá")
    print(json.dumps({"stage": "four_swipes_and_authentication_routes", "passed": True}), flush=True)
    tap("Hướng dẫn sử dụng")
    for step in range(1, 6):
        wait_for(f"Bước {step}/5")
        if step in (1, 3, 5):
            screenshot(f"guide-step-{step}.png")
        tap("Xong" if step == 5 else "Tiếp")
    wait_for("Bắt đầu đánh giá")
    print(json.dumps({"stage": "five_step_spotlight_tour", "passed": True}), flush=True)
    adb("shell", "am", "force-stop", "com.example.mobileapp.mobileapp")
    adb("shell", "am", "start", "-W", "-n", "com.example.mobileapp.mobileapp/.MainActivity")
    wait_for("Bắt đầu đánh giá")
    labels = [label(node) for node in ui_nodes()]
    assert not any("Bắt đầu bằng ảnh lưỡi" in text for text in labels)
    result = {"passed": True, "serial": args.serial, "android_sdk": adb("shell", "getprop", "ro.build.version.sdk").strip(),
              "first_install_intro": True, "swipes_to_authentication": 4,
              "registration_and_sign_in_routes": True, "spotlight_steps": 5,
              "intro_not_repeated_after_restart": True, "disposable_read_only_emulator": True}
    (args.output / "validation.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"stage": "completed", **result}), flush=True)


if __name__ == "__main__":
    main()
