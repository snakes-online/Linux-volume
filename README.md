# Linux-volume

一个开箱即用的**网页版 Linux 桌面**，部署在 [Hostless](https://hostless.cloud)。

浏览器打开地址就是桌面：窗口可拖动，自带终端、文件管理器、Firefox。

## 部署

1. Hostless 新建 app，选本仓库、分支 `main`；
2. 端口填 `3000`；
3. 想要数据不丢，给 app 挂一块磁盘到 `/config`。

## 镜像

- 基础镜像：`lscr.io/linuxserver/webtop:alpine-icewm`
- 桌面：icewm（轻量窗口管理器）
- 远程桌面：noVNC（WebSocket 上的 VNC）
- 端口：`3000`（HTTP）

## 注意

- 冷启动需要十几秒，第一次打开会等一会儿；
- 免费实例 CPU 配额较小，操作会有延迟感；
- 不挂磁盘的话，`/config` 里的改动在重启后清空。
