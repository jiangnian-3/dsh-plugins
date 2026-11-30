#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第二轮（2026-12-01）：上一轮 0/6 后的现成路子
# 1. openjdk-17 没有候选 -> 改 openjdk-21（仓库里有，jadx 能用）
# 2. yara-python-dex：manylinux 轮子被 uv 拒（Android 平台标签）-> 装 Termux 的 yara 库 +
#    autoconf/automake/libtool 后重试从源码编（2022 年 APKiD issue 证明 Termux 上能编成）
# 3. frida：Termux 没 apt 包、没 Android 轮子、manylinux 轮子被拒、源码编失败 ->
#    走 proot Ubuntu（glibc 环境，pip 正常装 manylinux 轮子），再包一层包装器
# 用法：bash /sdcard/Download/re-fix2.sh
LOG="$HOME/re-fix2.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第二轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://pypi.tuna.tsinghua.edu.cn/simple"

# ---------- 1. openjdk-21 ----------
echo ""
echo "### 1. openjdk-21（jadx 用）"
if command -v java >/dev/null 2>&1; then ok "java 已装 $(java -version 2>&1 | head -1)"; else
  pkg install -y openjdk-21 2>&1 | tail -2
  command -v java >/dev/null 2>&1 && ok "openjdk-21 装好 $(java -version 2>&1 | head -1)" || bad "openjdk-21 没装上"
fi

# ---------- 2. yara + android-re-mcp ----------
echo ""
echo "### 2. yara 库 + 编译依赖 + android-re-mcp"
pkg install -y yara autoconf automake libtool pkg-config 2>&1 | tail -2
if python3 -c "import yara" 2>/dev/null; then ok "yara-python 已装"; else
  uv pip install --system -i "$MIRROR" yara-python-dex 2>&1 | tail -5
  python3 -c "import yara" 2>/dev/null && ok "yara-python-dex 编好" || { echo "--- yara 编译报错（贴这段给我）---"; uv pip install --system -i "$MIRROR" yara-python-dex 2>&1 | grep -iE "error|Error|failed|No such|not found" | head -10; bad "yara-python-dex 没装上"; }
fi
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  uv pip install --system -i "$MIRROR" "android-re-mcp[all]" 2>&1 | tail -3
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 装好" || bad "android-re-mcp 没装上"
fi
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 3. frida（原生 Android 轮子，不用 proot/虚拟机） ----------
# 2026-12-01 Parallel 搜到：12EDiTUS/frida-termux-build，预编译好的 Android 轮子
# frida-17.9.10-cp37-abi3-android_24_arm64_v8a.whl（33MB，Python 3.13），
# patchelf 补 libpython3.13.so 修 _Py_NoneStruct 符号错。用户没 root，frida-server 不装，
# 用 Frida-Gadget 方式。不要走 proot/虚拟机（用户 2026-12-01 明确不要）。
echo ""
echo "### 3. frida + objection（原生 Android 轮子）"
if python3 -c "import frida" 2>/dev/null; then ok "frida 原生已装"; else
  pkg install -y patchelf 2>&1 | tail -1
  WHEEL="$HOME/frida-17.9.10-cp37-abi3-android_24_arm64_v8a.whl"
  [ -f "$WHEEL" ] || curl -sL -m 300 -o "$WHEEL" "https://github.com/12EDiTUS/frida-termux-build/raw/main/frida-17.9.10-cp37-abi3-android_24_arm64_v8a.whl"
  ls -lh "$WHEEL" 2>/dev/null | awk '{print "轮子大小:", $5}'
  uv pip install --system "$WHEEL" --force-reinstall 2>&1 | tail -2
  uv pip install --system -i "$MIRROR" frida-tools objection 2>&1 | tail -2
  SITE=$(python3 -c "import site; print(site.getsitepackages()[0])" 2>/dev/null)
  if [ -f "$SITE/frida/_frida.abi3.so" ]; then patchelf --add-needed libpython3.13.so "$SITE/frida/_frida.abi3.so" && echo "patchelf 已补"; fi
  python3 -c "import frida; print('frida', frida.__version__)" 2>&1 | tail -1
  python3 -c "import frida" 2>/dev/null && ok "frida 原生装好" || bad "frida 没装上"
  command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
  # LD_PRELOAD 别名（修 frida 命令行工具的符号问题）
  grep -q "Frida Alias Fix" "$HOME/.bashrc" 2>/dev/null || { echo "" >> "$HOME/.bashrc"; echo "# Frida Alias Fix" >> "$HOME/.bashrc"; echo 'alias frida="LD_PRELOAD=/data/data/com.termux/files/usr/lib/libpython3.13.so frida"' >> "$HOME/.bashrc"; echo 'alias frida-ps="LD_PRELOAD=/data/data/com.termux/files/usr/lib/libpython3.13.so frida-ps"' >> "$HOME/.bashrc"; }
fi

echo ""
echo "=== 修复第二轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
