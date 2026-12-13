# 网页版 Linux 桌面：Debian + icewm + noVNC
# 不用 linuxserver/webtop（它靠 s6-overlay，启动时要写 /run/s6，
# 而 Hostless 的容器根文件系统是只读的，会直接崩：s6-rmrf: Read-only file system）
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    TZ="Asia/Shanghai" \
    LANG="C.UTF-8" \
    HOME="/tmp/home"

RUN apt-get update && apt-get install -y --no-install-recommends \
      xvfb xauth icewm x11vnc novnc websockify xterm x11-xserver-utils x11-utils x11-apps x11-xkb-utils xkb-data procps xfonts-base rxvt-unicode fonts-noto-cjk fonts-noto-color-emoji fonts-symbola fonts-dejavu-core \
      pcmanfm unzip zip file-roller \
      git ca-certificates \
      fonts-wqy-zenhei \
      locales dbus-x11 \
      fcitx5 fcitx5-chinese-addons fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
      pulseaudio pulseaudio-utils ffmpeg nginx-light python3-minimal \
 && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/^# *zh_CN.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/' /etc/locale.gen \
 && locale-gen

# Chromium：容器里没有 namespace/GPU，必须关沙箱和 GPU，内存也小，参数写死在一个包装脚本里
RUN apt-get update && apt-get install -y --no-install-recommends chromium chromium-l10n \
 && rm -rf /var/lib/apt/lists/*

# 容器里没有 namespace/GPU：必须关沙箱；绝不能加 --disable-software-rasterizer，
# 否则没有 GPU 又没有软件光栅，页面就是纯白屏
RUN printf '%s\n' '#!/bin/sh' \
      'export PULSE_SERVER=unix:/tmp/pulse.sock' \
      'export PULSE_CLIENTCONFIG=/dev/null' \
      'exec /usr/bin/chromium --no-sandbox --disable-dev-shm-usage \' \
      '  --lang=zh-CN --accept-lang=zh-CN,zh \' \
      '  --disable-features=Translate,ChromeWhatsNewUI \' \
      '  --autoplay-policy=no-user-gesture-required \' \
      '  --window-size=1280,800 --no-first-run "$@"' \
      > /usr/local/bin/chrome \
 && chmod +x /usr/local/bin/chrome

# noVNC 包里没有 index.html，根路径会变成目录列表；给它一个直接自动连接的首页
# 注意跳 vnc2.html：Cloudflare 会把 vnc.html 缓存 4 小时，改名才能确保拿到新版本
RUN printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><title>Linux 桌面</title>' \
  '<meta http-equiv="refresh" content="0;url=vnc3.html?autoconnect=1&resize=remote&reconnect=1&reconnect_delay=1000&view_only=0">' \
  '</head><body style="background:#101418;color:#dbe6ef;font:15px/1.6 -apple-system,sans-serif;padding:24px">正在连接桌面…</body></html>' \
  > /usr/share/novnc/index.html

COPY audiotest.html /usr/share/novnc/audiotest.html
RUN cp /usr/share/novnc/audiotest.html /usr/share/novnc/a.html
COPY start.sh /opt/start.sh
COPY home-sync.sh /opt/home-sync.sh
COPY fcitx5-profile /opt/fcitx5-profile
COPY fcitx5-config /opt/fcitx5-config
COPY nginx.conf.tpl /opt/nginx.conf.tpl
COPY icewm-menu /opt/icewm-menu
COPY sound.js /usr/share/novnc/sound.js
COPY hls.min.js /usr/share/novnc/hls.min.js
COPY audio_srv.py /opt/audio_srv.py
RUN chmod +x /opt/start.sh /opt/home-sync.sh \
 && sed -i 's#</body>#<script src="hls.min.js?v=8"></script><script src="sound.js?v=10"></script></body>#' /usr/share/novnc/vnc.html \
 && cp /usr/share/novnc/vnc.html /usr/share/novnc/vnc3.html

# Hostless 注入 PORT（默认 8000），start.sh 会监听它；3000 留作本地调试
EXPOSE 8000 3000
ENTRYPOINT ["/opt/start.sh"]
