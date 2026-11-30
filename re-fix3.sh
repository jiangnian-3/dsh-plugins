#!/data/data/com.termux/files/usr/bin/bash
# RE 修复第三轮（2026-12-01）：第二轮 1/6 后的根因修复
# 1. openjdk-21 已 PASS，跳过
# 2. yara-python-dex 1.0.5 的 sdist 是坏的（缺 yara-python/README.rst，MobSF issue #2585
#    全网都中招）-> 改从 MobSF/yara-python-dex 的 git 源码装最新 1.0.9（源码里有 README），
#    再装 android-re-mcp[all] + --setup
# 3. frida 轮子上一轮只下了 272K（应 33MB，下载被截断）-> 循环重试下载，验到 >30MB 才装，
#    再装 frida-tools/objection + patchelf
# 用法：bash /sdcard/Download/re-fix3.sh
LOG="$HOME/re-fix3.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 修复第三轮开始 $(date) ==="
pass=0; fail=0
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }
MIRROR="https://pypi.tuna.tsinghua.edu.cn/simple"

# ---------- 1. yara-python-dex（git 源码）+ android-re-mcp ----------
echo ""
echo "### 1. yara-python-dex（git 源码 1.0.9）+ android-re-mcp"
if python3 -c "import yara" 2>/dev/null; then ok "yara 已装"; else
  uv pip install --system git+https://github.com/MobSF/yara-python-dex.git 2>&1 | tail -3
  python3 -c "import yara" 2>/dev/null && ok "yara-python-dex 装好" || bad "yara-python-dex 没装上（看上面报错）"
fi
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  uv pip install --system -i "$MIRROR" "android-re-mcp[all]" 2>&1 | tail -3
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 装好" || bad "android-re-mcp 没装上"
fi
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 2. frida（轮子重试下载 + 验大小） ----------
echo ""
echo "### 2. frida + objection（原生 Android 轮子）"
if python3 -c "import frida" 2>/dev/null; then ok "frida 已装"; else
  pkg install -y patchelf 2>&1 | tail -1
  WHEEL="$HOME/frida-17.9.10-cp37-abi3-android_24_arm64_v8a.whl"
  URL="https://github.com/12EDiTUS/frida-termux-build/raw/main/frida-17.9.10-cp37-abi3-android_24_arm64_v8a.whl"
  # 循环下，直到文件 >30MB（33MB 才是完整的）
  for i in 1 2 3; do
    SZ=$(stat -c%s "$WHEEL" 2>/dev/null || echo 0)
    if [ "$SZ" -gt 30000000 ]; then break; fi
    echo "下载轮子（第 $i 次，当前 $SZ 字节）…"
    curl -sL -m 600 -C - -o "$WHEEL" "$URL"
  done
  SZ=$(stat -c%s "$WHEEL" 2>/dev/null || echo 0)
  echo "轮子大小：$SZ 字节（完整约 33,062,467）"
  if [ "$SZ" -gt 30000000 ]; then
    uv pip install --system "$WHEEL" --force-reinstall 2>&1 | tail -2
    uv pip install --system -i "$MIRROR" frida-tools objection 2>&1 | tail -2
    SITE=$(python3 -c "import site; print(site.getsitepackages()[0])" 2>/dev/null)
    if [ -f "$SITE/frida/_frida.abi3.so" ]; then patchelf --add-needed libpython3.13.so "$SITE/frida/_frida.abi3.so" && echo "patchelf 已补"; fi
    python3 -c "import frida; print('frida', frida.__version__)" 2>&1 | tail -1
    python3 -c "import frida" 2>/dev/null && ok "frida 原生装好" || bad "frida 没装上"
    command -v objection >/dev/null 2>&1 && ok "objection 装好" || bad "objection 没装上"
    grep -q "Frida Alias Fix" "$HOME/.bashrc" 2>/dev/null || { echo "" >> "$HOME/.bashrc"; echo "# Frida Alias Fix" >> "$HOME/.bashrc"; echo 'alias frida="LD_PRELOAD=/data/data/com.termux/files/usr/lib/libpython3.13.so frida"' >> "$HOME/.bashrc"; echo 'alias frida-ps="LD_PRELOAD=/data/data/com.termux/files/usr/lib/libpython3.13.so frida-ps"' >> "$HOME/.bashrc"; }
  else
    bad "轮子没下完整（$SZ 字节），网络问题，重跑本脚本重试"
  fi
fi

echo ""
echo "=== 修复第三轮完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
