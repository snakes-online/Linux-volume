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

echo "[desktop] Xvfb :1 1440x900x24"
Xvfb :1 -screen 0 1440x900x24 -nolisten tcp -ac >/tmp/xvfb.log 2>&1 &
sleep 2

echo "[desktop] icewm"
icewm >/tmp/icewm.log 2>&1 &
sleep 3

# 壁纸放在 icewm 之后，否则会被 icewm 的默认黑底覆盖
xsetroot -solid "#ABCDEF" && echo "[desktop] wallpaper ok" || echo "[desktop] xsetroot failed"

echo "[desktop] xterm"
xterm -geometry 96x28+60+60 -fa "DejaVu Sans Mono" -fs 12 -bg "#101820" -fg "#e8f1f8" -T "欢迎" >/tmp/xterm.log 2>&1 &
sleep 3

echo "[desktop] ps:"; ps -ef 2>&1 | head -25
echo "[desktop] xterm log:"; head -15 /tmp/xterm.log 2>&1
echo "[desktop] icewm log:"; head -10 /tmp/icewm.log 2>&1
echo "[desktop] windows:"; xwininfo -root -children 2>&1 | head -15

echo "[desktop] x11vnc :5900"
x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -o /tmp/x11vnc.log >/dev/null 2>&1 &
sleep 2

echo "[desktop] noVNC/websockify :$WEBPORT (PORT=$PORT)"
websockify --web=/usr/share/novnc "$WEBPORT" 127.0.0.1:5900 &

wait
