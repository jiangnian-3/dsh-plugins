#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第四轮（2026-12-01）：根因版
# 根因（uv issue #17697）：uv 只有“两次读取之间”的超时（UV_HTTP_TIMEOUT，默认 30 秒），
# 没有总超时；网络一卡住不报错、只慢慢滴数据，uv 就永远等下去，也不重试、不报错。
# 国内直连 pypi.org 常常就是这种“半死不活”的连接。
# 修法：UV_HTTP_TIMEOUT=15（卡住 15 秒就报错，不无限等）+ --verbose（每一步都印出来，
# 哪一步卡住一目了然）+ 换阿里云镜像（国内镜像，pypi.org 直连太慢）
# 用法：bash /sdcard/Download/re-fix4.sh
LOG="$HOME/re-fix4.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第四轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://mirrors.aliyun.com/pypi/simple/"
export UV_HTTP_TIMEOUT=15

# ---------- 1. android-re-mcp（基础版，不带 [all]，不编 keystone） ----------
echo ""
echo "### 1. android-re-mcp（基础版）"
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  echo "正在装 android-re-mcp（--verbose，每一步都会印出来）…"
  stdbuf -oL -eL uv pip install --system --verbose -i "$MIRROR" android-re-mcp 2>&1 | stdbuf -oL tr '\r' '\n' | grep -v "^\s*$" | tail -30
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 基础版装好" || bad "android-re-mcp 没装上（看上面最后几行报错）"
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
  stdbuf -oL -eL uv pip install --system --verbose -i "$MIRROR" "frida==17.9.10" frida-tools objection 2>&1 | stdbuf -oL tr '\r' '\n' | grep -v "^\s*$" | tail -20
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
  command -v frida >/dev/null 2>&1 && ok "frida-tools 装好" || bad "frida-tools 没装上"
fi

echo ""
echo "=== 修复第四轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
