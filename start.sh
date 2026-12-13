#!/bin/sh
# 在只读根文件系统的容器里拉起一个 X 桌面 + VNC + noVNC
# 所有可写内容都放 /tmp（唯一确定可写的位置）
# Hostless 会注入 PORT，Web 服务必须监听这个端口
set -e

export HOME=/tmp/home
export DISPLAY=:1
export LANG=C.UTF-8
WEBPORT="${PORT:-8000}"

mkdir -p "$HOME" /tmp/.X11-unix /tmp/xdg
chmod 1777 /tmp/.X11-unix
chown 1000:1000 "$HOME" 2>/dev/null || true
export XDG_RUNTIME_DIR=/tmp/xdg

Xvfb :1 -screen 0 1440x900x24 -nolisten tcp -ac >/tmp/xvfb.log 2>&1 &
sleep 2

icewm >/tmp/icewm.log 2>&1 &
sleep 3
xsetroot -solid "#ABCDEF" || true

# 工作目录同步到 GitHub 私有仓库（需要 GITHUB_TOKEN 环境变量）
/opt/home-sync.sh >/tmp/home-sync.log 2>&1 &

# 容器安全策略不让 root 调 initgroups()，xterm 会因此退出；
# 用 urxvt 替代，并直接落在工作目录里
urxvt -geometry 100x30+80+80 -fn "xft:DejaVu Sans Mono:size=12" \
      -bg "#101820" -fg "#e8f1f8" \
      -e sh -c 'cd /tmp/home/work 2>/dev/null || true; exec /bin/sh' >/tmp/xterm.log 2>&1 &
sleep 3

x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -o /tmp/x11vnc.log >/dev/null 2>&1 &
sleep 2

websockify --web=/usr/share/novnc "$WEBPORT" 127.0.0.1:5900 >/tmp/websockify.log 2>&1 &
sleep 3

echo "=== DIAG START ==="
echo "-- chrome --"; /usr/local/bin/chrome --version 2>&1 | head -3
echo "-- xterm log --"; cat /tmp/xterm.log 2>&1
echo "-- windows --"; xwininfo -root -children 2>&1 | head -25
echo "=== DIAG END ==="
echo "-- sync --"; tail -5 /tmp/home-sync.log 2>&1
echo "-- df --"; df -h 2>&1 | head -10
echo "-- mem --"; free -m 2>&1 | head -4
echo "-- end2 --"

wait
