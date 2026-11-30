#!/data/data/com.termux/files/usr/bin/bash
# DSH pi profile 六插件一键安装
# modlens / dsh-session-tools / dsh-skills-anywhere / dsh-kb-match / dsh-fujiang-tools / dsh-dc
# 用法：bash ~/dsh-install-six.sh
# 注意：一次只装一个，一个安装要跑好几分钟（注册表下载慢、会重试），
# 全程别动它，别另开终端再跑安装，别中途杀进程。

set -u

PROFILE=pi
LOCK="$HOME/.dsh/profiles/$PROFILE/package.json.lock"

# 等锁释放：锁在且有安装进程在跑就等；锁在但没进程就是僵尸锁，直接删
wait_for_lock() {
  local n=0
  while [ -f "$LOCK" ]; do
    if ! pgrep -f "dsh.*plugin.*--profile $PROFILE" >/dev/null 2>&1; then
      echo "僵尸锁，删掉: $LOCK"
      rm -f "$LOCK"
      return 0
    fi
    n=$((n + 1))
    if [ "$n" -gt 200 ]; then
      echo "等锁超过 20 分钟，退出"
      return 1
    fi
    sleep 6
  done
  return 0
}

install_one() {
  local spec="$1"
  echo "=== 装 $spec ==="
  wait_for_lock || return 1
  dsh plugin --profile "$PROFILE" add "$spec"
  local rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "!!! $spec 安装失败，退出码 $rc"
    return "$rc"
  fi
  echo "=== $spec 装完 ==="
  return 0
}

# 三个自制插件的源码解到固定位置（已解过就跳过）
mkdir -p ~/dsh-plugins
[ -d ~/dsh-plugins/dsh-kb-match ] || tar -xzf /sdcard/Download/dsh-kb-match-0.1.0.tar.gz -C ~/dsh-plugins
[ -d ~/dsh-plugins/dsh-fujiang-tools ] || tar -xzf /sdcard/Download/dsh-fujiang-tools-0.1.0.tar.gz -C ~/dsh-plugins
[ -d ~/dsh-plugins/dsh-dc ] || tar -xzf /sdcard/Download/dsh-dc-0.1.0.tar.gz -C ~/dsh-plugins

# 顺序装六个，中途失败就停
install_one "$HOME/modlens" || exit 1
install_one "$HOME/dsh-session-tools" || exit 1
install_one "$HOME/dsh-skills-anywhere" || exit 1
install_one "$HOME/dsh-plugins/dsh-kb-match" || exit 1
install_one "$HOME/dsh-plugins/dsh-fujiang-tools" || exit 1
install_one "$HOME/dsh-plugins/dsh-dc" || exit 1

echo "=== 全部装完，验一遍 ==="
dsh --profile "$PROFILE" --dump-config | grep -iE "modlens|kb-match|fujiang-tools|dsh-dc|session-tools|skills-anywhere"
echo "=== 完成 ==="
