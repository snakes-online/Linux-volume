# 网页版 Linux 桌面（Alpine + icewm + noVNC）
FROM lscr.io/linuxserver/webtop:alpine-icewm

ENV TZ=Asia/Shanghai \
    PUID=1000 \
    PGID=1000 \
    TITLE=Hostless Desktop

# 桌面配置、家目录、装过的软件都写在这里；挂持久磁盘后重启不丢
VOLUME ["/config"]

EXPOSE 3000
