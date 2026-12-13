# 网页版 Linux 桌面：Debian + icewm + noVNC
# 不用 linuxserver/webtop（它靠 s6-overlay，启动时要写 /run/s6，
# 而 Hostless 的容器根文件系统是只读的，会直接崩：s6-rmrf: Read-only file system）
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    TZ="Asia/Shanghai" \
    LANG="C.UTF-8" \
    HOME="/tmp/home"

RUN apt-get update && apt-get install -y --no-install-recommends \
      xvfb xauth icewm x11vnc novnc websockify xterm \
      fonts-wqy-zenhei fonts-dejavu-core \
 && rm -rf /var/lib/apt/lists/*

COPY start.sh /opt/start.sh
RUN chmod +x /opt/start.sh

# Hostless 注入 PORT（默认 8000），start.sh 会监听它；3000 留作本地调试
EXPOSE 8000 3000
ENTRYPOINT ["/opt/start.sh"]
