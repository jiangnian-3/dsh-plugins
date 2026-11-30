#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第五轮（2026-12-01）：Parallel 搜到的根因 + 解法
# 根因：android-re-mcp -> mcp -> pydantic -> pydantic-core（Rust 扩展）
#   pydantic-core 在 PyPI 上没有 Android 轮子（只有 manylinux，Termux 装不上），
#   uv 就去手机上现编 Rust 源码 -> 编译地狱 -> 卡死（hermes-agent #47310 同款）。
#   且 uv 没有总超时（#17697），卡住不报错、没输出。
# 解法：TUR（Termux User Repository）有预编译的 pydantic-core Android 轮子，
#   放在它的 PyPI 索引里（2024 年专门为这问题建的）：
#   https://termux-user-repository.github.io/pypi/
#   用 --extra-index-url 把它加进来，uv 就能直接拿现成轮子，不用编。
# 用法：bash /sdcard/Download/re-fix5.sh
LOG="$HOME/re-fix5.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第五轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://mirrors.aliyun.com/pypi/simple/"
TUR="https://termux-user-repository.github.io/pypi/"
export UV_HTTP_TIMEOUT=15

# ---------- 0. 先装 pydantic（从 TUR 拿预编译的 pydantic-core） ----------
echo ""
echo "### 0. pydantic（TUR 预编译轮子）"
if python3 -c "import pydantic_core" 2>/dev/null; then ok "pydantic-core 已装"; else
  echo "正在从 TUR 装 pydantic（预编译 pydantic-core，不编 Rust）…"
  stdbuf -oL -eL uv pip install --system --verbose -i "$MIRROR" --extra-index-url "$TUR" pydantic 2>&1 | stdbuf -oL tr '\r' '\n' | grep -v "^\s*$"
  python3 -c "import pydantic_core; print('pydantic-core', pydantic_core.__version__)" 2>&1 | tail -1
  python3 -c "import pydantic_core" 2>/dev/null && ok "pydantic-core 预编译轮子装好" || bad "pydantic-core 没装上"
fi

# ---------- 1. android-re-mcp（基础版，带 TUR 索引） ----------
echo ""
echo "### 1. android-re-mcp（基础版）"
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  echo "正在装 android-re-mcp（带 TUR 索引）…"
  stdbuf -oL -eL uv pip install --system --verbose -i "$MIRROR" --extra-index-url "$TUR" android-re-mcp 2>&1 | stdbuf -oL tr '\r' '\n' | grep -v "^\s*$"
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 基础版装好" || bad "android-re-mcp 没装上"
fi
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 2. frida-tools + objection（frida 钉在 17.9.10） ----------
echo ""
echo "### 2. frida-tools + objection（frida==17.9.10）"
if command -v frida >/dev/null 2>&1 && command -v objection >/dev/null 2>&1; then ok "frida-tools + objection 已装"; else
  echo "正在装 frida-tools + objection…"
  stdbuf -oL -eL uv pip install --system --verbose -i "$MIRROR" --extra-index-url "$TUR" "frida==17.9.10" frida-tools objection 2>&1 | stdbuf -oL tr '\r' '\n' | grep -v "^\s*$"
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
  command -v frida >/dev/null 2>&1 && ok "frida-tools 装好" || bad "frida-tools 没装上"
fi

echo ""
echo "=== 修复第五轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
