#!/usr/bin/env bash
# Boot trigger and service watchdog for a Muse VM.
# /tmp is tmpfs: it is empty after every cell restart. The marker living
# there (NOT in persistent home) is therefore a reliable "already handled
# this boot" flag. A poll runs the enabled services' bootstrap scripts
# directly (they live in home, so there is nothing to mount or recreate
# first) when the marker is missing, or when a service whose autostart
# flag is set has no running process. Every other poll is a file test
# plus one process lookup per enabled service. Failed recoveries are
# counted and logged, and retried on the next poll; this hook never
# wakes the agent.
set -uo pipefail
source "$HATCH_HOOK_RUNTIME"

# Cull this hook's runtime log when it grows past 5 MB: the runtime
# appends one JSON record per poll, idle polls included, which is
# otherwise unbounded growth. Keeps the newest 2000 lines, rewritten
# in place so the file keeps its inode.
CULL_LOG="/home/hatch/hooks/logs/vm-boot-trigger.jsonl"
if [ -f "$CULL_LOG" ] && [ "$(stat -c %s "$CULL_LOG" 2>/dev/null || echo 0)" -gt 5242880 ]; then
  if tail -n 2000 "$CULL_LOG" > "$CULL_LOG.cull" 2>/dev/null; then
    cat "$CULL_LOG.cull" > "$CULL_LOG" 2>/dev/null || true
  fi
  rm -f "$CULL_LOG.cull"
fi

MARKER="/tmp/.vm-bootstrapped"
LOCK="/tmp/.vm-bootstrapped.lock"
FAILS="/tmp/.vm-bootstrap-fails"

# Names of the enabled services that have no running process. The
# process patterns are the ones the bootstrap scripts use.
services_down() {
  local down=""
  if [ -f /home/hatch/.config/vm-tailscale/autostart ] && \
     ! pgrep -f '[t]ailscaled --tun=userspace-networking' >/dev/null 2>&1; then
    down="tailscaled"
  fi
  if [ -f /home/hatch/.config/vm-api-bridge/autostart ] && \
     ! pgrep -f 'bridge/src/server\.py' >/dev/null 2>&1; then
    down="${down:+$down }api-bridge"
  fi
  if [ -f /home/hatch/.config/vm-albyhub/autostart ] && \
     ! pgrep -f '/home/hatch/albyhub/bin/albyhu[b]' >/dev/null 2>&1; then
    down="${down:+$down }albyhub"
  fi
  printf '%s' "$down"
}

# Run the bootstrap scripts of the enabled services. Each bootstrap is
# idempotent and its gating flag is checked here (inside the script
# there is no flag check for its own service).
run_bootstraps() {
  [ -f /home/hatch/.config/vm-tailscale/autostart ] && \
    /home/hatch/scripts/bootstrap-tailscale.sh >/dev/null 2>&1 || true
  [ -f /home/hatch/.config/vm-api-bridge/autostart ] && \
    /home/hatch/scripts/bootstrap-api-bridge.sh >/dev/null 2>&1 || true
  [ -f /home/hatch/.config/vm-albyhub/autostart ] && \
    /home/hatch/scripts/bootstrap-albyhub.sh >/dev/null 2>&1 || true
}

if [ -e "$MARKER" ]; then
  DOWN="$(services_down)"
  if [ -z "$DOWN" ]; then
    silent "marker present; enabled services running" '{}'
  fi
  REASON="service not running: $DOWN"
else
  REASON="first poll after boot"
fi

# Dry run: report what would happen, change nothing.
if [ "${HATCH_HOOK_DRY_RUN:-0}" = "1" ]; then
  log "dry-run: a live poll would run the bootstrap scripts here" "{\"dry_run\":true,\"reason\":\"$REASON\"}"
  silent "dry-run: would run the recovery" "{\"dry_run\":true,\"reason\":\"$REASON\"}"
fi

# Serialize: a recovery can take ~90s when the tunnel also needs starting.
exec 9>"$LOCK"
if ! flock -n 9; then
  silent "recovery already in progress in another poll" '{}'
fi

# Close the lock fd in the recovery child: daemons the bootstraps
# start must not inherit it, or they hold the recovery lock for
# their whole lifetime and later recoveries stall as "already in
# progress" (found in fresh-VM testing, 2026-12-23).
run_bootstraps 9>&-
DOWN="$(services_down)"
if [ -z "$DOWN" ]; then
  touch "$MARKER"
  rm -f "$FAILS"
  log "recovery succeeded" "{\"reason\":\"$REASON\"}"
  silent "enabled services running" "{\"reason\":\"$REASON\"}"
fi

# Failure: the marker is not written, so the next poll retries. Count
# the failed attempts of this run in the log; never wake the agent.
N="$(cat "$FAILS" 2>/dev/null || echo 0)"
case "$N" in ''|*[!0-9]*) N=0 ;; esac
N=$((N + 1))
echo "$N" > "$FAILS"
log "recovery failed; will retry next poll" "{\"attempt\":$N,\"reason\":\"$REASON\",\"services_down\":\"$DOWN\"}"
silent "recovery failed; retrying next poll" "{\"attempt\":$N}"
