#!/usr/bin/env bash
# Idempotent starter for the full (pixi-installed) tailscaled on a Muse VM.
# Called directly by the boot hook when the opt-in flag
# /home/hatch/.config/vm-tailscale/autostart exists, so this gives
# tailscaled boot autostart. Healthy path is a fast no-op; failures
# never propagate to the caller.
set -uo pipefail

STATE=/home/hatch/.local/state/tailscale
LOG="$STATE/bootstrap.log"
# The daemon binaries live in the pixi-base env (setup-pixi.sh), in
# home: userspace networking, statedir and socket as in INSTALL.md
# section 7, and a tailscaled that is already running is never
# disturbed or joined by a second one.
TS=/home/hatch/pixi-base/.pixi/envs/default/bin/tailscale
TSD=/home/hatch/pixi-base/.pixi/envs/default/bin/tailscaled
mkdir -p "$STATE" /run/tailscale

# Serialize (the daemon start takes seconds; polls/invocations can overlap).
# The daemon starts below close fd 9: it must not inherit this lock.
exec 9>"$STATE/bootstrap.lock"
flock -n 9 || exit 0

log() { printf '%s %s\n' "$(date -Is)" "$*" >>"$LOG" 2>/dev/null || true; }

# Keep a log to its newest 2000 lines once it passes 5 MB. Rewritten
# in place, so the daemon appending to it keeps its open file.
cull_log() {
  [ -f "$1" ] || return 0
  [ "$(wc -c < "$1" 2>/dev/null || echo 0)" -gt 5242880 ] || return 0
  if tail -n 2000 "$1" > "$1.cull" 2>/dev/null; then
    cat "$1.cull" > "$1" 2>/dev/null || true
  fi
  rm -f "$1.cull"
}
cull_log "$STATE/tailscaled.log"
cull_log "$LOG"

# Optional outbound module (INSTALL.md section 12), off unless its
# flag exists: the standard install is receive-only, with no local
# proxies and no tailnet SSH settings.
OUTBOUND_FLAG=/home/hatch/.config/vm-tailscale/outbound
# Point the system ssh config at the tailnet SSH settings. /etc does
# not survive a reboot, so this runs every time the module is on.
SSH_INC=/etc/ssh/ssh_config.d/tailnet.conf
SSH_LINE='Include /home/hatch/.ssh/tailnet.conf'
if [ -f "$OUTBOUND_FLAG" ] && [ -f /home/hatch/.ssh/tailnet.conf ] && [ -d /etc/ssh/ssh_config.d ] && \
   [ "$(cat "$SSH_INC" 2>/dev/null)" != "$SSH_LINE" ]; then
  if printf '%s\n' "$SSH_LINE" > "$SSH_INC" 2>/dev/null; then
    log "wrote $SSH_INC"
  else
    log "cannot write $SSH_INC"
  fi
elif [ ! -f "$OUTBOUND_FLAG" ] && [ "$(cat "$SSH_INC" 2>/dev/null)" = "$SSH_LINE" ]; then
  # Module off: remove the include we wrote, so disabling undoes it.
  rm -f "$SSH_INC" 2>/dev/null && log "removed $SSH_INC (outbound module off)"
fi
# The proxies are daemon start flags, so toggling the module on a
# running daemon takes effect only at its next restart. Record the
# state the daemon was started with and log once when they differ.
OUTBOUND_STATE="$STATE/outbound-applied"
outbound_now=0; [ -f "$OUTBOUND_FLAG" ] && outbound_now=1

[ -x "$TSD" ] || { log "tailscaled binary missing; run setup-pixi.sh"; exit 0; }

backend() { "$TS" status --json 2>/dev/null | jq -r '.BackendState // "NoState"' 2>/dev/null || echo NoState; }

if ! pgrep -f '[t]ailscaled --tun=userspace-networking' >/dev/null; then
  # Critical: the daemon must NOT inherit the proxy env, any of the six
  # variables (HTTP_PROXY, HTTPS_PROXY, ALL_PROXY, upper and lower case).
  # Registration through the proxy fails (400 / reset), and with ALL_PROXY
  # left in, DERP and control-plane connections go to the proxy and are
  # dropped, so the node shows offline; direct works.
  # With the optional outbound module on, two local proxies are the
  # VM's own way out to the tailnet: userspace mode adds no
  # interface or routes (INSTALL.md section 12). What they can
  # reach is still decided by the tailnet policy.
  if [ -f "$OUTBOUND_FLAG" ]; then
    env -u HTTPS_PROXY -u HTTP_PROXY -u ALL_PROXY \
      -u https_proxy -u http_proxy -u all_proxy \
      setsid "$TSD" --tun=userspace-networking --statedir="$STATE" \
        --socks5-server=localhost:1055 --outbound-http-proxy-listen=localhost:1056 \
        >>"$STATE/tailscaled.log" 2>&1 9>&- &
  else
    env -u HTTPS_PROXY -u HTTP_PROXY -u ALL_PROXY \
      -u https_proxy -u http_proxy -u all_proxy \
      setsid "$TSD" --tun=userspace-networking --statedir="$STATE" \
        >>"$STATE/tailscaled.log" 2>&1 9>&- &
  fi
  printf '%s\n' "$outbound_now" > "$OUTBOUND_STATE" 2>/dev/null || true
  log "tailscaled started"
  for _ in $(seq 1 15); do
    sleep 1
    [ "$(backend)" != "NoState" ] && break
  done
fi

if pgrep -f '[t]ailscaled --tun=userspace-networking' >/dev/null && \
   [ -f "$OUTBOUND_STATE" ] && [ "$(cat "$OUTBOUND_STATE" 2>/dev/null)" != "$outbound_now" ] && \
   [ "$(cat "$STATE/outbound-notified" 2>/dev/null)" != "$outbound_now" ]; then
  log "outbound module toggled; proxies change only when tailscaled restarts"
  printf '%s\n' "$outbound_now" > "$STATE/outbound-notified" 2>/dev/null || true
fi

ST="$(backend)"
if [ "$ST" = "Starting" ]; then
  for _ in $(seq 1 10); do sleep 1; ST="$(backend)"; [ "$ST" != "Starting" ] && break; done
fi
case "$ST" in
  Running) : ;;                                        # already connected
  Starting) log "still starting after 10s; leaving it to connect" ;;
  Stopped) timeout 30 "$TS" up >>"$LOG" 2>&1 || log "tailscale up failed"
           log "reconnected via tailscale up" ;;
  NeedsLogin) log "node needs a manual login; skipping" ;;
  *) log "unexpected backend state: $ST" ;;
esac
exit 0
