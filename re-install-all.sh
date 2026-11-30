#!/data/data/com.termux/files/usr/bin/bash
# RE 缺口一键安装脚本（Termux）
# 装：mitmproxy、frida-tools+objection、android-re-mcp[all]、jadx-headless-mcp、
#     Android RE skill、dsh-security
# 不装：tshark（Termux apt 里没候选，暂无解）
# 用法：从 /sdcard/Download 直接跑：bash /sdcard/Download/re-install-all.sh
# 耗时较长（android-re-mcp --setup 要下几个工具），跑的时候别关 Termux，
# 别同时跑别的 dsh 命令。mitmproxy 用官方独立 aarch64 二进制 + glibc 加载器，
# 不编译（2026-12-01 实测 12.3.1 可用，见 MEMORY）。

LOG="$HOME/re-install-all.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== RE 一键安装开始 $(date) ==="

pass=0; fail=0
step() { echo ""; echo "### $1"; }
ok()   { echo "PASS: $1"; pass=$((pass+1)); }
bad()  { echo "FAIL: $1"; fail=$((fail+1)); }

MIRROR="https://pypi.tuna.tsinghua.edu.cn/simple"
UV="uv pip install --system -i $MIRROR"

# ---------- 0. 前置 ----------
step "0. 前置：CFLAGS + 确认 rust/uv"
export CFLAGS="-Wno-incompatible-function-pointer-types"
command -v uv >/dev/null 2>&1 && ok "uv 已装" || bad "uv 未装（先 pkg install uv）"
command -v rustc >/dev/null 2>&1 && ok "rust 已装" || { pkg install -y rust 2>&1 | tail -2; command -v rustc >/dev/null 2>&1 && ok "rust 装好" || bad "rust 装不上"; }

# ---------- 1. mitmproxy（官方独立 aarch64 二进制 + glibc 加载器，不编译） ----------
step "1. mitmproxy"
GLIBC_LD="/data/data/com.termux/files/usr/glibc/lib/ld-linux-aarch64.so.1"
GLIBC_LIBS="/data/data/com.termux/files/usr/glibc/lib:/data/data/com.termux/files/usr/lib"
if command -v mitmproxy >/dev/null 2>&1 && mitmproxy --version 2>/dev/null | grep -qi mitmproxy; then ok "mitmproxy 已装 $(mitmproxy --version 2>/dev/null | head -1)"; else
  TAG=$(curl -s -m 20 https://api.github.com/repos/mitmproxy/mitmproxy/releases/latest | grep '"tag_name"' | head -1 | cut -d'"' -f4)
  TAG=${TAG:-v12.3.1}
  VER=${TAG#v}
  echo "下 mitmproxy $VER aarch64 独立包…"
  mkdir -p "$HOME/mitmproxy-bin" "$HOME/.local/bin"
  curl -sL -m 300 -o /tmp/mitmproxy.tar.gz "https://downloads.mitmproxy.org/$VER/mitmproxy-$VER-linux-aarch64.tar.gz" && tar -xzf /tmp/mitmproxy.tar.gz -C "$HOME/mitmproxy-bin" && rm -f /tmp/mitmproxy.tar.gz
  for t in mitmproxy mitmweb mitmdump; do
    printf '#!/data/data/com.termux/files/usr/bin/bash\nexec %s --library-path %s "$HOME/mitmproxy-bin/%s" "$@"\n' "$GLIBC_LD" "$GLIBC_LIBS" "$t" > "$HOME/.local/bin/$t"
    chmod +x "$HOME/.local/bin/$t"
  done
  mitmproxy --version 2>&1 | head -2
  command -v mitmproxy >/dev/null 2>&1 && mitmproxy --version 2>/dev/null | grep -qi mitmproxy && ok "mitmproxy 装好 $(mitmproxy --version 2>/dev/null | head -1)" || bad "mitmproxy 没装上（看上面报错）"
fi

# ---------- 2. frida-tools + objection ----------
step "2. frida-tools + objection"
if command -v frida >/dev/null 2>&1 && command -v objection >/dev/null 2>&1; then ok "frida + objection 已装"; else
  $UV frida-tools objection 2>&1 | tail -3
  command -v frida >/dev/null 2>&1 && command -v objection >/dev/null 2>&1 && ok "frida + objection 装好" || bad "frida/objection 没装上"
fi

# ---------- 3. android-re-mcp[all] ----------
step "3. android-re-mcp[all]"
if command -v android-re-mcp >/dev/null 2>&1; then ok "android-re-mcp 已装"; else
  $UV "android-re-mcp[all]" 2>&1 | tail -3
  command -v android-re-mcp >/dev/null 2>&1 && ok "android-re-mcp 装好" || bad "android-re-mcp 没装上"
fi

# ---------- 4. android-re-mcp --setup（下 apktool/jadx/签名器） ----------
step "4. android-re-mcp --setup"
if [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ]; then ok "~/tools 已有内容，跳过 --setup"; else
  android-re-mcp --setup 2>&1 | tail -5
  [ -d "$HOME/tools" ] && [ -n "$(ls "$HOME/tools" 2>/dev/null)" ] && ok "--setup 下好工具" || bad "--setup 没下到工具"
fi

# ---------- 5. openjdk-17（jadx 要用） ----------
step "5. openjdk-17"
if command -v java >/dev/null 2>&1; then ok "java 已装 $(java -version 2>&1 | head -1)"; else
  pkg install -y openjdk-17 2>&1 | tail -2
  command -v java >/dev/null 2>&1 && ok "openjdk-17 装好" || bad "openjdk-17 没装上"
fi

# ---------- 6. jadx-headless-mcp fat jar ----------
step "6. jadx-headless-mcp fat jar"
JADX_DIR="$HOME/jadx-headless-mcp"
mkdir -p "$JADX_DIR"
JAR=$(ls "$JADX_DIR"/jadx-headless-mcp-*-all.jar 2>/dev/null | head -1)
if [ -n "$JAR" ]; then ok "fat jar 已有：$JAR"; else
  TAG=$(curl -s -m 20 https://api.github.com/repos/1013503897/jadx-headless-mcp/releases/latest | grep '"tag_name"' | head -1 | cut -d'"' -f4)
  if [ -n "$TAG" ]; then
    echo "最新版：$TAG，正在下载 fat jar…"
    curl -sL -m 300 -o "$JADX_DIR/jadx-headless-mcp-$TAG-all.jar" "https://github.com/1013503897/jadx-headless-mcp/releases/download/$TAG/jadx-headless-mcp-$TAG-all.jar"
    ls -lh "$JADX_DIR"/jadx-headless-mcp-*-all.jar 2>/dev/null | head -2
    [ -s "$JADX_DIR/jadx-headless-mcp-$TAG-all.jar" ] && ok "fat jar 下好" || bad "fat jar 下载失败，手动去 https://github.com/1013503897/jadx-headless-mcp/releases 下"
  else
    bad "拿不到最新版本号（GitHub API 不通），手动去 https://github.com/1013503897/jadx-headless-mcp/releases 下 fat jar 放到 $JADX_DIR/"
  fi
fi

# ---------- 7. Android RE skill ----------
step "7. Android RE skill"
if [ -d "$HOME/.dsh/skills/android-re" ] || [ -L "$HOME/.dsh/skills/android-re" ]; then ok "android-re skill 已装"; else
  [ -d "$HOME/android-re-skill" ] || git clone https://github.com/SimoneAvogadro/android-reverse-engineering-skill "$HOME/android-re-skill" 2>&1 | tail -2
  mkdir -p "$HOME/.dsh/skills"
  ln -s "$HOME/android-re-skill/plugins/android-reverse-engineering/skills/android-reverse-engineering" "$HOME/.dsh/skills/android-re" 2>/dev/null
  [ -e "$HOME/.dsh/skills/android-re/SKILL.md" ] && ok "android-re skill 装好" || bad "android-re skill 没装上"
fi

# ---------- 8. dsh-security（进 pi profile） ----------
step "8. dsh-security"
if dsh --profile pi --dump-config 2>/dev/null | grep -qi "dsh-security"; then ok "dsh-security 已在 pi 里"; else
  [ -d "$HOME/dsh-security" ] || git clone https://github.com/id7869/dsh-security.git "$HOME/dsh-security" 2>&1 | tail -2
  # 等 DSH 锁空闲（一次只装一个）
  for i in $(seq 1 30); do
    if pgrep -af "dsh plugin" >/dev/null 2>&1; then echo "等 DSH 安装锁…（$i/30）"; sleep 10; else break; fi
  done
  LOCK="$HOME/.dsh/profiles/pi/package.json.lock"
  if [ -f "$LOCK" ] && ! pgrep -af "dsh plugin" >/dev/null 2>&1; then echo "删僵尸锁"; rm -f "$LOCK"; fi
  dsh plugin --profile pi add "$HOME/dsh-security" 2>&1 | tail -3
  dsh --profile pi --dump-config 2>/dev/null | grep -qi "dsh-security" && ok "dsh-security 装进 pi" || bad "dsh-security 没进 pi（看上面输出）"
fi

# ---------- 汇总 ----------
echo ""
echo "=== 完成 $(date)：PASS $pass，FAIL $fail ==="
echo "日志：$LOG"
[ "$fail" -gt 0 ] && echo "有 FAIL 的项，看上面对应步骤的报错再处理。" || echo "全部通过。重启 TUI 后让 DS 列 skills/tools 验一遍。"
