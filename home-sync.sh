#!/bin/sh
# 把桌面里的工作目录 $HOME/work 同步到 GitHub 私有仓库，实现"重启不丢"
# 环境变量：
#   GITHUB_TOKEN  fine-grained PAT，只需目标仓库的 Contents: Read and write
#   HOME_REPO     可选，默认 snakes-online/Linux-volume-home
set +x

REPO="${HOME_REPO:-snakes-online/Linux-volume-home}"
TOKEN="${GITHUB_TOKEN:-}"
WORK="$HOME/work"

mkdir -p "$WORK"

if [ -z "$TOKEN" ]; then
  echo "[home-sync] 未设置 GITHUB_TOKEN，工作目录不会跨重启保留"
  exit 0
fi

AUTH="https://x-access-token:${TOKEN}@github.com/${REPO}.git"
PLAIN="https://github.com/${REPO}.git"

if [ -d "$WORK/.git" ]; then
  cd "$WORK" || exit 0
  git remote set-url origin "$PLAIN" 2>/dev/null
  git pull --rebase --autostash -q origin main 2>/dev/null
else
  if ! git clone -q "$AUTH" "$WORK" 2>/dev/null; then
    mkdir -p "$WORK"
    cd "$WORK" || exit 0
    git init -q
    git remote add origin "$PLAIN" 2>/dev/null
    git checkout -q -b main 2>/dev/null
  fi
fi

cd "$WORK" || exit 0
git config user.name "hostless-desktop"
git config user.email "desktop@hostless.local"
# token 只放在推送命令里，不写进 .git/config
git remote set-url origin "$PLAIN" 2>/dev/null
# 每次启动留个时间戳，用来验证同步链路是不是通的
date '+boot at %F %T %Z' > "$WORK/.last-boot"
echo "[home-sync] 工作目录就绪：$WORK"

while true; do
  sleep 90
  cd "$WORK" || continue
  if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    git add -A 2>/dev/null
    git commit -qm "auto: $(date '+%F %T')" 2>/dev/null
    if git push -q "$AUTH" HEAD:main 2>/dev/null; then
      echo "[home-sync] 已推送 $(date '+%H:%M:%S')"
    else
      echo "[home-sync] 推送失败，下一次重试"
    fi
  fi
done
