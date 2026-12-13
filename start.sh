#!/bin/sh
# 在只读根文件系统的容器里拉起一个 X 桌面 + VNC + noVNC
# 所有可写内容都放 /tmp（唯一确定可写的位置）
set -e

export HOME=/tmp/home
export DISPLAY=:1

mkdir -p "$HOME" /tmp/.X11-unix /tmp/xdg /tmp/run
chmod 1777 /tmp/.X11-unix
export XDG_RUNTIME_DIR=/tmp/xdg

echo "[desktop] Xvfb :1 1280x720x24"
Xvfb :1 -screen 0 1280x720x24 -nolisten tcp -ac &
sleep 2

echo "[desktop] icewm"
icewm >/tmp/icewm.log 2>&1 &

echo "[desktop] x11vnc :5900"
x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -o /tmp/x11vnc.log &
sleep 2

echo "[desktop] noVNC/websockify :3000"
websockify --web=/usr/share/novnc 3000 127.0.0.1:5900 &

wait
