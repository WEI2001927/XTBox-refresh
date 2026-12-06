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

    ("界面文案", "读取开关状态"),
    ("界面文案", "解除写通道锁定"),
    ("界面文案", "选择固件文件（.bin）"),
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

    ("类型符号", "XTBoxCore"),
    ("类型符号", "XTBoxBLE"),
    ("类型符号", "XTBoxEngine"),
    ("类型符号", "XTRxDemux"),
    ("类型符号", "XTWriteQueue"),
    ("类型符号", "XTCrc32"),
    ("类型符号", "XTFrame"),
    ("类型符号", "XTSwitch"),
    ("类型符号", "XTOTA"),
    ("类型符号", "covertConfirmed"),
]


# 原版 App 的开关文案 —— 本轮按镜像站（index.html / app.js 的 SW_DEFS）重写，
# 这些字样故意不再出现；保留在这里是为了说清"少了什么、换成了什么"，不是遗漏。
RELABELED = [
    ("界面文案", "本地直连 · 无后端 · 数据不出口", "已删除（按要求去掉头部副标题）"),
    ("界面文案", "XT盒子 iOS 1.0", "小特盒子 2.0（改名）"),
    ("类型符号", "knownFirmwareTable", "已删除（版本对照板块下线）"),
    ("固件表", "稳定版 1.1.49（3 / Y）", "已删除（版本对照板块下线）"),
    ("固件表", "Model YL 专用 1.1.49", "已删除（版本对照板块下线）"),
    ("固件表", "仅 YL，未实车验收", "已删除（版本对照板块下线）"),
    ("界面文案", "辅助功能开关", "功能开关（去掉 2 · 序号）"),
    ("界面文案", "红绿灯自动启停", "0x3FD 红绿灯启停"),
    ("界面文案", "绕过 / 召唤解锁", "EAP 界面层级注入 + 召唤解锁（拆成两行）"),
    ("界面文案", "以上两项是红绿灯启停的子功能，需要 V-R4 固件；母开关关闭时它们不生效。", "红灯停稳后绿灯亮自动起步（须固件支持；还须开下面的闸门使能）"),
    ("界面文案", "把已开启的辅助功能一次性关掉。模式位（高速门控 / 绿灯续行）会保留，不会被误清。", "「全部关闭」只清功能位，模式位…保留，不会被误清。"),
]

# 对齐镜像站后必须出现的新文案（正向校验：漏了就是没对齐）
MIRROR = [
    ("开关", "连上盒子后，这里会列出可开/关的功能，勾选即时写入盒子并自动回读校验。"),
    ("开关", "带 🔒 的行要刷改造固件才解锁：到「固件」页换一版改造固件刷进去，回来锁就开了。"),
    ("开关", "0x293 全程 AP"),
    ("开关", "自动变道 / AP 注入"),
    ("开关", "0x3FD 红绿灯启停"),
    ("开关", "交通灯识别启停"),
    ("开关", "🚦 绿灯续行"),
    ("开关", "↳ 绿灯续行使能"),
    ("开关", "0x3C2 免打扰"),
    ("开关", "方向盘滚轮抑制"),
    ("开关", "EAP 界面层级注入"),
    ("开关", "召唤解锁"),
    ("开关", "⚠ 闸门使能未开，此功能不会生效"),
    ("开关", "开关改动会立即写入盒子。写入后自动回读校验，回读一致才算成功。"),
    ("固件", "选择固件与刷写"),
    ("固件", "预检"),
    ("固件", "头长字段"),
    ("固件", "完整性值"),
    ("固件", "我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。"),
    ("固件", "点一行就选中并收起抽屉"),
    ("固件", "展开完整说明"),
    ("连接", "连接盒子"),
    ("连接", "选择盒子并连接"),
    ("连接", "刷新状态"),
    ("连接", "正在搜附近的小特盒子"),
]

# 本轮新增、原版与镜像站都没有的文案（正向校验：改坏了要能发现）
ADDED = [
    ("安全须知", "实车测试安全须知"),
    ("安全须知", "测试前必做： ① 车辆停稳、挂 P 档、空载；② 选封闭场地或空旷路段"),
    ("安全须知", "一次只开一个功能，确认表现正常再开下一个，不要同时叠加多个改动"),
    ("安全须知", "严禁在公共道路上启用或测试，仅限在封闭场地内做功能验证"),
    ("安全须知", "建议每次测试前后各记录一次车辆状态（仪表、报警、续航）"),
]


# 有意修订的检查点：保留原文来源，同时允许本轮明确替换的新文案。
# 不跳过检查、不减少检查点；匹配替换项会单独显示 REVISED，避免冒称逐字一致。
REVISED_TEXT = {
    "服务就绪，单次写入上限 ": "服务与通知就绪，单次写入上限 ",
    "危险帧守卫拦下 144/0（门控字节 ": "危险帧守卫拦下 TX 144/0",
    "ℹ️ 144/0 门控字节 0x%02X（照官方逻辑放行）": "保存指令已被门禁拦截",
    "连上盒子后，这里会列出可开/关的功能，勾选即时写入盒子并自动回读校验。": "连接盒子并同步状态后，可操作下列开关。写入后会自动回读校验，界面以盒子实际返回的状态为准。",
    "带 🔒 的行要刷改造固件才解锁：到「固件」页换一版改造固件刷进去，回来锁就开了。": "标注「需固件支持」的功能是否生效，取决于盒子当前固件及车辆条件。待刷文件的选择不代表设备已支持；状态读回一致也不等于功能效果已通过实车验证。",
    "开关改动会立即写入盒子。写入后自动回读校验，回读一致才算成功。": "开关改动会立即写入盒子。写入后自动回读校验，回读一致表示设置位已同步。",
    "展开完整说明": "展开说明",
}


def match_text(blob, text):
    if text.encode("utf-8") in blob:
        return True, "FOUND  ", text
    replacement = REVISED_TEXT.get(text)
    if replacement and replacement.encode("utf-8") in blob:
        return True, "REVISED", text + " → " + replacement
    return False, "MISSING", text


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
        found, verdict, description = match_text(blob, text)
        print(f"  {verdict}  {description}")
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

    print("\n[镜像站对齐]")
    m_ok = m_miss = 0
    for group, text in MIRROR:
        found, verdict, description = match_text(blob, text)
        print(f"  {verdict}  [{group}] {description}")
        if found:
            m_ok += 1
        else:
            m_miss += 1

    print("\n[本轮新增文案]")
    a_ok = a_miss = 0
    for group, text in ADDED:
        found = text.encode("utf-8") in blob
        print(f"  {'FOUND  ' if found else 'MISSING'}  [{group}] {text[:34]}")
        if found: a_ok += 1
        else:     a_miss += 1

    print("\n[按镜像站重写（原版文案，主动弃用）]")
    for group, text, new in RELABELED:
        print(f"  RELABELED  {text}  →  {new}")

    print("\nREVISED 为上方明确列出的有意修订检查点，不表示与原版或镜像站逐字一致。")
    print(f"\n汇总：原版语料 {ok}/{ok + miss}   镜像站文案 {m_ok}/{m_ok + m_miss}   新增文案 {a_ok}/{a_ok + a_miss}")
    return 0 if (miss == 0 and m_miss == 0 and a_miss == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
