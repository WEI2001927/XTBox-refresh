#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
parity_check.py — 复刻工程 ↔ 原始 IPA 的常量一致性自检

把复刻源码里声明的协议常量、状态名、界面文案，逐条到原始二进制里找一遍。
全部 FOUND 说明复刻用到的常量都能在原 App 里找到出处；MISSING 的要么是新增，
要么是写错了。

用法：
    python3 tools/parity_check.py ../XTBox-1.0-unsigned.ipa
    python3 tools/parity_check.py            # 默认用上一级的 ipa
"""
import sys
import zipfile
import os

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_IPA = os.path.join(HERE, "..", "..", "XTBox-1.0-unsigned.ipa")

# (分组, 文本) —— 必须能在原始二进制里找到
EXPECT = [
    ("UUID", "3fc5b87c-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "3fc5b4a0-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "3fc5b5c2-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "3fc5c678-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "3fc5b67c-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "3fc5b721-bcc1-11ee-a506-0242ac120002"),
    ("UUID", "6e400001-b5a3-f393-e0a9-e50e24dcca9e"),
    ("UUID", "6e400002-b5a3-f393-e0a9-e50e24dcca9e"),
    ("UUID", "6e400003-b5a3-f393-e0a9-e50e24dcca9e"),

    ("OTA 状态", "IDLE"),
    ("OTA 状态", "ENTERING_OTA"),
    ("OTA 状态", "FLASHING"),
    ("OTA 状态", "REBOOTING"),
    ("OTA 状态", "VERIFYING"),
    ("OTA 状态", "RECOVERING"),

    ("界面文案", "XT盒子 iOS 1.0"),
    ("界面文案", "本地直连 · 无后端 · 数据不出口"),
    ("界面文案", "辅助功能开关"),
    ("界面文案", "读取开关状态"),
    ("界面文案", "红绿灯自动启停"),
    ("界面文案", "绕过 / 召唤解锁"),
    ("界面文案", "解除写通道锁定"),
    ("界面文案", "选择固件文件（.bin）"),
    ("界面文案", "以上两项是红绿灯启停的子功能，需要 V-R4 固件；母开关关闭时它们不生效。"),
    ("界面文案", "把已开启的辅助功能一次性关掉。模式位（高速门控 / 绿灯续行）会保留，不会被误清。"),
    ("界面文案", "刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。"),
    ("界面文案", "⚠️ 请注意固件是否正确，选错可能导致盒子变砖"),

    ("错误提示", "页帧长度必须恰好 "),
    ("错误提示", "总页数应为 "),
    ("错误提示", "协议版本应为 "),
    ("错误提示", "rsv 保留位必须为 0（实际 "),
    ("错误提示", "首两字节不是 58 44 / 58 54"),
    ("错误提示", "写入超时，请靠近盒子重试"),
    ("错误提示", "未获得蓝牙权限，请在 设置 → 隐私 → 蓝牙 中允许本 App"),

    ("日志", "服务就绪，单次写入上限 "),
    ("日志", "危险帧守卫拦下 144/0（门控字节 "),
    ("日志", "ℹ️ 144/0 门控字节 0x%02X（照官方逻辑放行）"),
    ("日志", "固件 CRC32 与清单不符，已中止"),
    ("日志", "⚠️ 等待盒子重启超时；确认盒子正常后可手动解除锁定"),

    ("固件表", "官方原版 1.1.49"),
    ("固件表", "稳定版 1.1.49（3 / Y）"),
    ("固件表", "Model YL 专用 1.1.49"),
    ("固件表", "仅 YL，未实车验收"),

    ("类型符号", "XTBoxCore"),
    ("类型符号", "XTBoxBLE"),
    ("类型符号", "XTBoxEngine"),
    ("类型符号", "XTRxDemux"),
    ("类型符号", "XTWriteQueue"),
    ("类型符号", "XTCrc32"),
    ("类型符号", "XTFrame"),
    ("类型符号", "XTSwitch"),
    ("类型符号", "XTOTA"),
    ("类型符号", "knownFirmwareTable"),
    ("类型符号", "covertConfirmed"),
]


def main():
    ipa = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_IPA
    if not os.path.exists(ipa):
        print("找不到 IPA：", ipa)
        return 2

    with zipfile.ZipFile(ipa) as z:
        name = next(n for n in z.namelist() if n.endswith("XTBox.app/XTBox"))
        blob = z.read(name)

    ok = miss = 0
    missing = []
    last_group = None
    for group, text in EXPECT:
        if group != last_group:
            print(f"\n[{group}]")
            last_group = group
        found = text.encode("utf-8") in blob
        print(f"  {'FOUND  ' if found else 'MISSING'}  {text}")
        if found:
            ok += 1
        else:
            miss += 1
            missing.append((group, text))

    print(f"\n合计 FOUND {ok}   MISSING {miss}")
    if missing:
        print("缺失项：")
        for g, t in missing:
            print(f"  - [{g}] {t}")
    return 0 if miss == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
