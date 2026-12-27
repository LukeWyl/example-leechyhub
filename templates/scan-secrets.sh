#!/usr/bin/env bash
# 发布前敏感信息初筛工具：只检查常见模式，不能替代人工逐文件审阅。
# 用法：bash scan-secrets.sh [目录，默认当前目录]

TARGET="${1:-.}"
SELF="$(basename "$0")"

echo "==> Scanning: $TARGET"
echo "==> 1) Credentials / keys"
grep -rnI -E '(PASSWORD|SECRET|TOKEN|API_KEY|APPSECRET|PRIVATE_KEY)[[:space:]]*[:=]' \
  "$TARGET" --exclude="$SELF" --exclude-dir=.git --exclude='*.lock' || true

echo "==> 2) Email addresses"
grep -rnI -E '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' \
  "$TARGET" --exclude="$SELF" --exclude-dir=.git --exclude='*.lock' || true

echo "==> 3) IPv4 addresses (exclude 127.0.0.1 / 0.0.0.0 / 255.255.255.255)"
grep -rnI -E '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' \
  "$TARGET" --exclude="$SELF" --exclude-dir=.git --exclude='*.lock' \
  | grep -Ev '\b(127\.0\.0\.1|0\.0\.0\.0|255\.255\.255\.255|1\.1\.1\.1|8\.8\.8\.8)\b' || true

echo "==> 4) URLs / domains"
grep -rnI -E 'https?://[A-Za-z0-9.-]+' \
  "$TARGET" --exclude="$SELF" --exclude-dir=.git --exclude='*.lock' \
  | grep -Ev 'https?://(127\.0\.0\.1|localhost|example\.com|example\.org)' || true

echo "==> 5) Absolute personal paths"
grep -rnI -E '(/Users/|/home/|C:\\Users\\|[A-Za-z]:/GitHub/)' \
  "$TARGET" --exclude="$SELF" --exclude-dir=.git --exclude='*.lock' || true

echo "==> Done. Any hit must be reviewed manually."
