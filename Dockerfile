# 网页版 Linux 桌面（Alpine + icewm + noVNC）
# 浏览器打开 https://desktop.hostless.app 即得一个 Linux 桌面
FROM lscr.io/linuxserver/webtop:alpine-icewm

# 时区、运行用户、窗口标题（值含空格必须加引号，否则 buildkit 报 Syntax error）
ENV TZ="Asia/Shanghai" \
    PUID="1000" \
    PGID="1000" \
    TITLE="Hostless Desktop"

# noVNC 的 HTTP 端口
EXPOSE 3000
