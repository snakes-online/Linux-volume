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
export XDG_RUNTIME_DIR=/tmp/xdg

Xvfb :1 -screen 0 1440x900x24 -nolisten tcp -ac >/tmp/xvfb.log 2>&1 &
sleep 2

icewm >/tmp/icewm.log 2>&1 &
sleep 3
xsetroot -solid "#ABCDEF" || true

# 先放一个时钟，验证 X 客户端能显示（不依赖终端字体）
xclock -geometry 200x200+1150+60 >/tmp/xclock.log 2>&1 &

# 终端：显式用 Xft 字体，并用 -hold 保证窗口不因 shell 退出而关闭
xterm -geometry 96x28+60+60 -fa "DejaVu Sans Mono" -fs 12 -bg "#101820" -fg "#e8f1f8" -hold >/tmp/xterm.log 2>&1 &
sleep 3

x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -o /tmp/x11vnc.log >/dev/null 2>&1 &
sleep 2

websockify --web=/usr/share/novnc "$WEBPORT" 127.0.0.1:5900 >/tmp/websockify.log 2>&1 &
sleep 3

echo "=== DIAG START ==="
echo "-- xterm log --"; cat /tmp/xterm.log 2>&1
echo "-- xclock log --"; cat /tmp/xclock.log 2>&1
echo "-- windows --"; xwininfo -root -children 2>&1 | head -25
echo "=== DIAG END ==="

wait
