#!/bin/sh
# 在只读根文件系统的容器里拉起一个 X 桌面 + VNC + noVNC
# 所有可写内容都放 /tmp（唯一确定可写的位置）
# Hostless 会注入 PORT，Web 服务必须监听这个端口
set -e

export HOME=/tmp/home
export DISPLAY=:1
export LANG=zh_CN.UTF-8
export XMODIFIERS=@im=fcitx
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
WEBPORT="${PORT:-8000}"

mkdir -p "$HOME" /tmp/.X11-unix /tmp/xdg
chmod 1777 /tmp/.X11-unix
chown 1000:1000 "$HOME" 2>/dev/null || true
export XDG_RUNTIME_DIR=/tmp/xdg

Xvfb :1 -screen 0 1440x900x24 -nolisten tcp -ac >/tmp/xvfb.log 2>&1 &
sleep 2

# 虚拟声卡：容器里没有 /dev/snd，也没有任何声音硬件。
# 用 pulse 的空设备(null sink)接管，应用（chromium）就"有"声音输出了，
# 再把这个设备的 monitor 用 ffmpeg 编成 mp3 推成 HTTP 直播，浏览器那边就能听到
export PULSE_SERVER=unix:/tmp/pulse.sock
pulseaudio -n -D --exit-idle-time=-1 --disallow-exit \
  -L "module-native-protocol-unix socket=/tmp/pulse.sock auth-anonymous=1" \
  -L "module-null-sink sink_name=desktop rate=44100 channels=2" \
  -L "module-always-sink" >/tmp/pulse.log 2>&1 || true
sleep 2

# null sink 在没有客户端播放时不会产生任何数据，ffmpeg 抓它的 monitor 会一直卡在探测阶段、
# 永远不开始监听。所以先挂一个"永远在播静音"的客户端，让这个假声卡一直有数据流。
ffmpeg -nostdin -loglevel error -re -f lavfi -i anullsrc=r=44100:cl=stereo \
       -c:a pcm_s16le -f pulse desktop >/tmp/keepalive.log 2>&1 &

# D-Bus 会话 + fcitx5 输入法（默认拼音，Ctrl+Space 切换）
eval "$(dbus-launch --sh-syntax)"
mkdir -p "$HOME/.config/fcitx5"
if [ ! -f "$HOME/.config/fcitx5/profile" ]; then
  cp /opt/fcitx5-profile "$HOME/.config/fcitx5/profile"
fi
# 浏览器会拦 Ctrl+Space，所以额外给了 Ctrl+Shift+Space / Super+Space 两个触发键
if [ ! -f "$HOME/.config/fcitx5/config" ]; then
  cp /opt/fcitx5-config "$HOME/.config/fcitx5/config"
fi
fcitx5 -d --replace >/tmp/fcitx5.log 2>&1
sleep 3

# icewm 自带菜单是英文的，换成中文菜单，并把开始按钮写成中文
mkdir -p "$HOME/.icewm"
cp /opt/icewm-menu "$HOME/.icewm/menu"
printf '%s\n' 'TaskBarStartMenu="菜单"' 'TaskBarShowClock=1' > "$HOME/.icewm/preferences"

icewm >/tmp/icewm.log 2>&1 &
sleep 3
xsetroot -solid "#ABCDEF" || true

# 工作目录同步到 GitHub 私有仓库（需要 GITHUB_TOKEN 环境变量）
/opt/home-sync.sh >/tmp/home-sync.log 2>&1 &

# 容器安全策略不让 root 调 initgroups()，xterm 会因此退出；
# 用 urxvt 替代，并直接落在工作目录里
urxvt -geometry 100x30+80+80 -fn "xft:DejaVu Sans Mono:size=12,xft:WenQuanYi Zen Hei:pixelsize=16" \
      -bg "#101820" -fg "#e8f1f8" \
      -e sh -c 'cd /tmp/home/work 2>/dev/null || true; exec /bin/sh' >/tmp/xterm.log 2>&1 &
sleep 3

x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -o /tmp/x11vnc.log >/dev/null 2>&1 &
sleep 2

# 声音直播：pulse 空设备的 monitor -> mp3 -> 本地 9100，nginx 反代成 /stream
# ffmpeg 的 -listen 1 只服务一个连接，客户端断开就退出，所以套一层 while 自动重来
# 注意子 shell 里必须关掉 set -e，否则 ffmpeg 一旦失败整个循环就退出了
(
  set +e
  sleep 2
  while true; do
    ffmpeg -nostdin -loglevel info -fflags +igndts+genpts \
           -use_wallclock_as_timestamps 1 -f pulse -i desktop.monitor \
           -c:a pcm_s16le -ar 44100 -ac 2 \
           -f wav -listen 1 http://127.0.0.1:9100/ >>/tmp/ffmpeg.log 2>&1
    echo "[audio] ffmpeg 退出($?)，1 秒后重启" >> /tmp/ffmpeg.log
    sleep 1
  done
) &

# Hostless 只给一个端口，nginx 当总入口：静态 noVNC + /websockify + /audio.mp3
websockify 6080 127.0.0.1:5900 >/tmp/websockify.log 2>&1 &
sleep 2
sed "s/__PORT__/$WEBPORT/g" /opt/nginx.conf.tpl > /tmp/nginx.conf

echo "=== DIAG START ==="
echo "-- chrome --"; /usr/local/bin/chrome --version 2>&1 | head -3
echo "-- xterm log --"; cat /tmp/xterm.log 2>&1
echo "-- windows --"; xwininfo -root -children 2>&1 | head -25
echo "=== DIAG END ==="
echo "-- fcitx5 --"; fcitx5-remote -n 2>&1; tail -6 /tmp/fcitx5.log 2>&1
echo "-- pulse --"; tail -6 /tmp/pulse.log 2>&1; pactl list short sinks 2>&1 | head -5
echo "-- ffmpeg --"; tail -6 /tmp/ffmpeg.log 2>&1
echo "-- sync --"; tail -5 /tmp/home-sync.log 2>&1
echo "-- df --"; df -h 2>&1 | head -10
echo "-- mem --"; free -m 2>&1 | head -4
echo "-- end2 --"

exec nginx -c /tmp/nginx.conf -g 'daemon off;'
