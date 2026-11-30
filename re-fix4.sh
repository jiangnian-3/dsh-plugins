#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第四轮（2026-12-01）：不编译、不虚拟机、尽量最新版（用户立规）
# 1. keystone-engine 不编了（2020 老包、只有源码）-> android-re-mcp 装不带 [all] 的基础版，
#    跳过 keystone/apkid 那些附加工具
# 2. frida-tools + objection：纯 Python 轮子，不编译；frida 钉在已装好的 17.9.10
#    （17.9.10 是 Termux 能用的最新 Android 轮子，再新的只有 manylinux 轮子，装不上）
# 用法：bash /sdcard/Download/re-fix4.sh
LOG="$HOME/re-fix4.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第四轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://pypi.org/simple"

# ---------- 1. android-re-mcp（基础版，不带 [all]，不编 keystone） ----------
echo ""
echo "### 1. android-re-mcp（基础版）"
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  echo "正在装 android-re-mcp（uv 解析依赖要几分钟，期间没输出是正常的）…"
  stdbuf -oL -eL uv pip install --system -i "$MIRROR" android-re-mcp 2>&1 | stdbuf -oL tr '\r' '\n' | tail -3
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 基础版装好" || bad "android-re-mcp 没装上"
fi
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 2. frida-tools + objection（frida 钉在 17.9.10，纯轮子不编译） ----------
echo ""
echo "### 2. frida-tools + objection（frida==17.9.10）"
if command -v frida >/dev/null 2>&1 && command -v objection >/dev/null 2>&1; then ok "frida-tools + objection 已装"; else
  echo "正在装 frida-tools + objection…"
  stdbuf -oL -eL uv pip install --system -i "$MIRROR" "frida==17.9.10" frida-tools objection 2>&1 | stdbuf -oL tr '\r' '\n' | tail -3
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
  command -v frida >/dev/null 2>&1 && ok "frida-tools 装好" || bad "frida-tools 没装上"
fi

echo ""
echo "=== 修复第四轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
