#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第四轮（2026-12-01）：第三轮 2/5 后的剩余两项
# 1. android-re-mcp 卡在 keystone-engine 0.9.2（2020 年的老包，只有源码，没有任何轮子，
#    必须 CMake 编 C++ 核心）-> 装 cmake 后重试编；编不成则退回装不带 [all] 的基础版
# 2. objection：装 frida-tools 时 uv 想把 frida 升到 17.30.0（没轮子、编失败）->
#    把 frida 钉在已装好的 17.9.10 再装 frida-tools + objection
# 用法：bash /sdcard/Download/re-fix4.sh
LOG="$HOME/re-fix4.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第四轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://pypi.tuna.tsinghua.edu.cn/simple"

# ---------- 1. keystone + android-re-mcp ----------
echo ""
echo "### 1. keystone-engine + android-re-mcp"
if ! python3 -c "import keystone" 2>/dev/null; then
  pkg install -y cmake 2>&1 | tail -1
  uv pip install --system -i "$MIRROR" keystone-engine 2>&1 | tail -3
  python3 -c "import keystone; print('keystone ok')" 2>&1 | tail -1
fi
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  uv pip install --system -i "$MIRROR" "android-re-mcp[all]" 2>&1 | tail -3
  if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp[all] 装好"; else
    echo "[all] 不行，退回基础版（不要 keystone/apkid 那些附加工具）…"
    uv pip install --system -i "$MIRROR" android-re-mcp 2>&1 | tail -3
    command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 基础版装好" || bad "android-re-mcp 没装上"
  fi
fi
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 2. frida-tools + objection（frida 钉在 17.9.10） ----------
echo ""
echo "### 2. frida-tools + objection（frida==17.9.10）"
if command -v frida >/dev/null 2>&1 && command -v objection >/dev/null 2>&1; then ok "frida-tools + objection 已装"; else
  uv pip install --system -i "$MIRROR" "frida==17.9.10" frida-tools objection 2>&1 | tail -3
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
  command -v frida >/dev/null 2>&1 && ok "frida-tools 装好" || bad "frida-tools 没装上"
fi

echo ""
echo "=== 修复第四轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
