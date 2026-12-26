#!/bin/sh
set -eu
if [ -n "${TS_AUTHKEY:-}" ]; then
  tailscaled --tun=userspace-networking --state=mem: --socket=/tmp/ts.sock --socks5-server=127.0.0.1:1055 &
  for i in $(seq 1 20); do [ -S /tmp/ts.sock ] && break; sleep 1; done
  tailscale --socket=/tmp/ts.sock up --auth-key="$TS_AUTHKEY" --accept-dns=false --hostname=dive38 --timeout=25s || echo "WDA unavailable"
fi
exec uvicorn main:app --host 0.0.0.0 --port "${PORT:-7860}" --no-access-log --ws-max-size 6500000 --limit-concurrency 20
