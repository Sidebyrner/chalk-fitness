#!/usr/bin/env bash
# Pull, rebuild and restart the Chalk server. Run as root inside the container:
#   /opt/chalk/server/deploy/update.sh
set -euo pipefail

cd /opt/chalk
as_chalk() { runuser -u chalk -- env HOME=/opt/chalk "$@"; }

before=$(as_chalk git rev-parse --short HEAD)
as_chalk git pull --ff-only
after=$(as_chalk git rev-parse --short HEAD)
echo "chalk: ${before} -> ${after}"

cd /opt/chalk/server
as_chalk npm ci
as_chalk npm test
as_chalk npm run build

if ! cmp -s deploy/chalk.service /etc/systemd/system/chalk.service; then
  install -m 644 deploy/chalk.service /etc/systemd/system/chalk.service
  systemctl daemon-reload
  echo "chalk: systemd unit updated"
fi

systemctl restart chalk
sleep 2
systemctl --no-pager --lines=5 status chalk
curl -fsS http://127.0.0.1:8787/healthz && echo
