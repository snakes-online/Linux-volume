# Linux-volume

在 Hostless 上跑一台**网页版 Linux 桌面**：浏览器打开 `https://desktop.hostless.app`，就是一个跑在容器里的 Linux 桌面（Xvfb + icewm + x11vnc + noVNC），免绑卡、免费额度内。

## 现状

- 线上地址：https://desktop.hostless.app
- 规格：Standard（0.5 vCPU / 1024 MB），免费额度内
- 桌面组件：Xvfb（1440×900）+ icewm + urxvt 终端 + x11vnc + noVNC
- 无持久盘：容器重启后 `/tmp` 里的东西全部清空

## 这套 Dockerfile 踩过的坑（都是实测结论）

1. **不能用 `lscr.io/linuxserver/webtop`**：它靠 s6-overlay 初始化，启动时要写 `/run/s6`，而 Hostless 的容器根文件系统是**只读**的，直接崩：
   `s6-rmrf: fatal: unable to remove /run/s6: Read-only file system`
   → 改成自己从 `debian:bookworm-slim` 装 Xvfb/icewm/x11vnc/noVNC。
2. **端口必须读 `PORT`**：Hostless 注入 `PORT=8000`（私有地址 `http://desktop.internal:8000`），写死 3000 会导致健康检查（TCP 探针）一直不过、网关永远显示「Preparing your app」。`start.sh` 里用 `${PORT:-8000}`。
3. **`ENV` 值带空格必须加引号**：`TITLE=Hostless Desktop` 会让 buildkit 报
   `Syntax error - can't find = in "Desktop"`。
4. **`xterm` 起不来**：Debian 的 xterm 在 root 下 spawn shell 时会调 `initgroups()`，容器禁止，报
   `xterm: Error 28, errno 1: Operation not permitted / spawn: initgroups() failed`；
   `setpriv` 降权又被 `allowPrivilegeEscalation=false` 挡掉 → 改用 **urxvt**（rxvt-unicode）。
5. **壁纸要在 icewm 启动之后画**：`xsetroot -solid` 放在 icewm 前会被 icewm 的默认黑底盖掉。
6. **可写目录只有 `/tmp`**：`HOME` 设成 `/tmp/home`，`XDG_RUNTIME_DIR` 设 `/tmp/xdg`。

## 本地构建/调试

```sh
docker build -t webtop-lite .
docker run --rm -p 8000:8000 -e PORT=8000 webtop-lite
# 打开 http://localhost:8000
```

## 工作目录持久化（GitHub 当磁盘）

容器没有持久盘，所以把 `~/work` 同步到私有仓库 [`Linux-volume-home`](https://github.com/snakes-online/Linux-volume-home)：

- 启动时 `git clone`/`pull` 到 `/tmp/home/work`，终端默认就在这个目录；
- 每 90 秒扫一次改动，有变化就 `commit` + `push`（`/opt/home-sync.sh`）。

启用需要在 Hostless 的 **Settings → Environment variables** 里加一个变量：

| 变量名 | 值 |
| --- | --- |
| `GITHUB_TOKEN` | fine-grained PAT，**只勾选 `Linux-volume-home` 仓库**，权限给 `Contents: Read and write` |
| `HOME_REPO`（可选） | 默认 `snakes-online/Linux-volume-home` |

没设 `GITHUB_TOKEN` 时脚本只打印提示、不同步，桌面照常能用。token 只出现在 push 命令里，不写进 `.git/config`。

## 中文与输入法

- `LANG=zh_CN.UTF-8`（镜像构建时 `locale-gen` 生成），界面和程序输出都是中文；
- 输入法是 **fcitx5 + 拼音**（`fcitx5-chinese-addons`），随桌面一起启动（`dbus-launch` + `fcitx5 -d`）；
- 组件：`XMODIFIERS=@im=fcitx`、`GTK_IM_MODULE=fcitx`、`QT_IM_MODULE=fcitx`——Chromium 走 GTK 模块，urxvt 走 XIM；
- 触发键：`Ctrl+Space`、`Ctrl+Shift+Space`、`Super+Space`、`Zenkaku_Hankaku`。**浏览器会吃掉 `Ctrl+Space`**，实测 `Ctrl+Shift+Space` 一定能用；
- 字体：`fonts-wqy-zenhei`（文泉驿正黑）负责中文渲染，urxvt 的字体串里也加了 fallback。

## 已知限制

- 0.5 vCPU / 1 GB、无 GPU：只能跑终端和轻量 GUI，别指望浏览器、IDE。
- 无持久盘：Hostless 挂盘需要绑定支付方式，安装的软件和文件重启就没了。想长期用，把东西写进 Dockerfile。
- 空闲会被平台休眠，再次访问需要等 10～20 秒冷启动。
