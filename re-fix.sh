#!/data/data/com.termux/files/usr/bin/bash
# RE 安装失败 4 项修复（2026-12-01）：全部走现成，不编译
# 1. openjdk-17：pkg update 后重装（源列表过期导致 no installation candidate）
# 2. frida：PyPI 预编译 manylinux aarch64 轮子直接装（cp37-abi3，支持 Python 3.13）
# 3. yara-python-dex：预装 1.1.0 预编译轮子（cp313 manylinux aarch64），再装 android-re-mcp[all]
# 4. android-re-mcp --setup
# 用法：bash /sdcard/Download/re-fix.sh
LOG="$HOME/re-fix.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://pypi.tuna.tsinghua.edu.cn/simple"

# ---------- 1. openjdk-17 ----------
echo ""
echo "### 1. openjdk-17"
if command -v java >/dev/null 2>&1; then ok "java 已装 $(java -version 2>&1 | head -1)"; else
  pkg update -y 2>&1 | tail -2
  pkg install -y openjdk-17 2>&1 | tail -2
  command -v java >/dev/null 2>&1 && ok "openjdk-17 装好" || bad "openjdk-17 没装上"
fi

# ---------- 2. frida + objection ----------
echo ""
echo "### 2. frida + objection"
if python3 -c "import frida" 2>/dev/null; then ok "frida 已装"; else
  uv pip install --system "https://files.pythonhosted.org/packages/1e/05/16279626430dd367d856e1c0cc255c9dc6ee4fe5f9d605369533a5d9b11c/frida-17.30.0-cp37-abi3-manylinux_2_17_aarch64.whl" 2>&1 | tail -3
  python3 -c "import frida; print('frida', frida.__version__)" 2>&1 | tail -1
  python3 -c "import frida" 2>/dev/null && ok "frida 装好" || bad "frida 没装上（轮子装了但 import 失败，可能是 Bionic 载不了 glibc 的 .so）"
fi
if command -v objection >/dev/null 2>&1; then ok "objection 已装"; else
  uv pip install --system -i "$MIRROR" objection 2>&1 | tail -2
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
fi

# ---------- 3. yara-python-dex + android-re-mcp ----------
echo ""
echo "### 3. yara-python-dex + android-re-mcp"
if python3 -c "import yara" 2>/dev/null; then ok "yara 已装"; else
  uv pip install --system "https://files.pythonhosted.org/packages/8d/d0/eef1c772009678317bfa4ff17495ac06cce51cf9a45c05f072ddc2dced2f/yara_python_dex-1.1.0-cp313-cp313-manylinux2014_aarch64.manylinux_2_17_aarch64.manylinux_2_28_aarch64.whl" 2>&1 | tail -3
  python3 -c "import yara" 2>/dev/null && ok "yara-python-dex 装好" || bad "yara-python-dex 没装上"
fi
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  uv pip install --system -i "$MIRROR" "android-re-mcp[all]" 2>&1 | tail -3
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 装好" || bad "android-re-mcp 没装上"
fi

# ---------- 4. android-re-mcp --setup ----------
echo ""
echo "### 4. android-re-mcp --setup"
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容，跳过 --setup"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

echo ""
echo "=== 修复完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
