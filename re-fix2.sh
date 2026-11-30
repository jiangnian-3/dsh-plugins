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

# ---------- 3. frida（proot Ubuntu） ----------
echo ""
echo "### 3. frida + objection（proot Ubuntu）"
if python3 -c "import frida" 2>/dev/null; then ok "frida 原生已装"; else
  if ! command -v proot-distro >/dev/null 2>&1; then pkg install -y proot-distro 2>&1 | tail -1; fi
  if ! proot-distro list 2>/dev/null | grep -qi ubuntu; then echo "装 Ubuntu（比较大，耐心等）…"; proot-distro install ubuntu 2>&1 | tail -2; fi
  proot-distro login ubuntu -- bash -c "apt update -y >/dev/null 2>&1; apt install -y python3-pip >/dev/null 2>&1; pip3 install --break-system-packages frida-tools objection 2>&1 | tail -2; python3 -c 'import frida; print(\"frida\", frida.__version__)'" 2>&1 | tail -4
  # 包装器：Termux 里直接打 frida / objection 就进 Ubuntu 跑
  for t in frida objection frida-ps frida-ls-devices; do
    printf '#!/data/data/com.termux/files/usr/bin/bash\nexec proot-distro login ubuntu -- %s "$@"\n' "$t" > "$HOME/.local/bin/$t"
    chmod +x "$HOME/.local/bin/$t"
  done
  proot-distro login ubuntu -- python3 -c "import frida" 2>/dev/null && ok "frida 装进 Ubuntu，包装器已建" || bad "Ubuntu 里 frida 没装上"
fi

echo ""
echo "=== 修复第二轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
