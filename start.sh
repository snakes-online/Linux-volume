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
mkdir -p /tmp/diag
for i in 1 2 3 4 5 6 7 8 9 10; do xdpyinfo >/dev/null 2>&1 && break; sleep 1; done
sleep 1
# Xvfb 默认 keymap 不是 us，浏览器发过来的键位会错位/丢键（p 和空格都打不进去），必须显式设置并确认成功
setxkbmap -layout us -model pc105 -v 10 >/tmp/diag/setxkbmap.log 2>&1
echo "rc=$?" >>/tmp/diag/setxkbmap.log
xmodmap -pke >/tmp/diag/xmodmap.txt 2>&1
setxkbmap -query >/tmp/diag/xkbquery.txt 2>&1
locale >/tmp/diag/locale.txt 2>&1
fc-list >/tmp/diag/fonts.txt 2>&1
fc-match emoji >>/tmp/diag/fonts.txt 2>&1

# 虚拟声卡：容器里没有 /dev/snd，也没有任何声音硬件。
# 用 pulse 的空设备(null sink)接管，应用（chromium）就"有"声音输出了，
# 再把这个设备的 monitor 用 ffmpeg 编成 mp3 推成 HTTP 直播，浏览器那边就能听到
export PULSE_SERVER=unix:/tmp/pulse.sock
# 注意：不要用 module-null-sink 的 monitor 当录音源，这个容器里读它直接报
# "-t: Input/output error"。改用 module-pipe-sink，把声音写成 FIFO，再按裸 PCM 读
rm -f /tmp/audio.fifo; mkfifo /tmp/audio.fifo
pulseaudio -n -D --exit-idle-time=-1 --disallow-exit \
  -L "module-native-protocol-unix socket=/tmp/pulse.sock auth-anonymous=1" \
  -L "module-pipe-sink file=/tmp/audio.fifo format=s16le rate=44100 channels=2 sink_name=desktop" \
  -L "module-always-sink" >/tmp/pulse.log 2>&1 || true
sleep 2

# null sink 在没有客户端播放时不会产生任何数据，ffmpeg 抓它的 monitor 会一直卡在探测阶段、
# 永远不开始监听。所以先挂一个"永远在播静音"的客户端，让这个假声卡一直有数据流。
# 保活必须"按实时速度"往声卡送静音：pacat 灌 /dev/zero 会全速写，
# FIFO 里瞬间堆满数据，ffmpeg 全速编码，声音就会快进/爆音
ffmpeg -nostdin -loglevel error -re -f lavfi -i anullsrc \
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
# 默认停在英文状态，否则敲字母会进拼音候选，看起来像"打不出字"
fcitx5-remote -c >/dev/null 2>&1 || true

# icewm 自带菜单是英文的，换成中文菜单，并把开始按钮写成中文
mkdir -p "$HOME/.icewm"
cp /opt/icewm-menu "$HOME/.icewm/menu"
printf '%s\n' 'TaskBarStartMenu="菜单"' 'TaskBarShowClock=1' \
  'TaskBarClockLeds=0' 'TimeFormat="%H:%M:%S"' 'TaskBarClockOnRoot=1' > "$HOME/.icewm/preferences"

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

x11vnc -display :1 -forever -shared -nopw -rfbport 5900 -noxdamage -xkb -repeat -o /tmp/x11vnc.log >/dev/null 2>&1 &
sleep 2

# 声音直播：pulse 空设备的 monitor -> AAC -> 本地 9100 广播（支持多个客户端）
python3 /opt/audio_srv.py >/tmp/audio_srv.out 2>&1 &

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

# 音频状态快照，供 /diag/audio.txt 外部排查
(
  while true; do
    {
      echo "== time"; date
      echo "== sinks"; pactl list short sinks 2>&1
      echo "== sink-inputs"; pactl list short sink-inputs 2>&1
      echo "== default-sink"; pactl get-default-sink 2>&1
      echo "== clients"; pactl list short clients 2>&1
      echo "== fifo"; ls -l /tmp/audio.fifo 2>&1
      echo "== keepalive-log"; tail -3 /tmp/keepalive.log 2>&1
      echo "== audio_srv-log"; tail -5 /tmp/audio_srv.log 2>&1
      echo "== hls"; ls -l /tmp/hls 2>&1 | tail -3
    } > /tmp/diag/audio.tmp 2>&1
    mv /tmp/diag/audio.tmp /tmp/diag/audio.txt
    sleep 5
  done
) &

exec nginx -c /tmp/nginx.conf -g 'daemon off;'
