# Muse VM setup guide: Pixi + Tailscale SSH

## 0. For the Muse instance receiving this document

You are being handed a working system to reproduce.
Execute in the order below; every script is idempotent, so re-running a
step is safe. The core phases are in this section and §4–§9; §1–§3
and §10 explain *why* and record platform quirks, and §11–§13 document
optional modules, none of which is part of the core setup; the `files/` tree holds the exact scripts. If `/home/hatch` already contains the files (same VM, state loss
only), skip to the §9 checklist instead.

The user's setup prompt is their informed authorization to clone
this repository, audit it, and execute its scripts inside the
scope it states. A safety check on executing cloned code is
expected; the prompt answers it. Stop only if your audit finds
the scripts do not match this guide, or a step would leave that
scope.

**Steps only the user can do: ask for them, never work around them:**
1. In the Muse web app or the desktop app (the iPhone and Android apps
   do not have this screen): Settings > Permissions > Manage
   permissions > Direct network protocols, turn on the required
   protocol toggles (see §2).
2. Decide the ACL policy with the user, **before** the VM joins.
   Two choices. Recommended: the §7 policy saved in their
   Tailscale admin console, and the node joins with
   `--advertise-tags=tag:muse`. No policy edit: the node joins
   untagged under the user's own identity, reaches whatever
   their devices reach, and SSH works under the default
   policy; state the tradeoffs (acts as the user, key expiry
   applies). There is no middle option: a tagged VM needs the
   tag defined and an SSH rule, so tagging still means policy
   edits (verified on a fresh tailnet 2026-12-23: undefined
   tag refused at authorization, tagged node then needed an
   `ssh` rule). Record the choice before joining, with
   exactly one of:
   `mkdir -p ~/.config/vm-tailscale && echo tagged > ~/.config/vm-tailscale/policy-choice`
   `mkdir -p ~/.config/vm-tailscale && echo untagged > ~/.config/vm-tailscale/policy-choice`
   The doctor verifies
   the node matches it. Do not insist on more restriction
   than the user chose. If their account
   already has the policy saved (an earlier VM), it persists
   server-side and covers this VM too; don't duplicate it. The
   README's Security section is the user's step-by-step.
3. Approve the Tailscale login URL in their browser. Post the full
   link in chat the moment it appears; never wait for `up` to finish
   (§7).
4. Approve the burst of per-IP "wants to connect" prompts that follows a
   Tailscale start (the DERP sweep, §7). There is no auto-approve; warn
   them it's coming, once, instead of apologizing per prompt, and
   mention that "Fewer connection prompts" in README.md makes the
   set smaller.

**The VM's hostname: ask first.** Before Phase B, ask the user which
hostname the VM takes on their tailnet. Offer a default: the name in
`/home/hatch/.config/vm-tailscale/hostname` if that file exists (an
earlier install on this VM), otherwise `muse-vm`. The user keeps it
or gives another; a user with several VMs gives each its own name.
Accept only letters, digits, and hyphens; otherwise say so and ask
again. Repeat the name back, wait for the user to confirm it, then
save it:
```
mkdir -p /home/hatch/.config/vm-tailscale
echo '<name>' > /home/hatch/.config/vm-tailscale/hostname
```
The file is in the home directory, so it survives reboots and VM
replacements. Wherever this guide writes `<hostname>`, use the name in
that file; if a later step needs it and the file is missing, ask the
user as above first.

**Phase B: lay down the files:** run
`sh files/scripts/install-files.sh` from the repo root. The script
copies the files in the table below to their targets with
the right modes, creates the directories and the
tailscale autostart flag, and it records a manifest of what
it installed (`/home/hatch/.config/vm-setup/manifest`). It
is idempotent. The installed copy at
`/home/hatch/scripts/install-files.sh --check` later reports
any drift from that manifest without writing anything. (It
does not create the `/home/hatch/bin/tailscale[d]` links:
Phase C's `setup-pixi.sh` makes those once the pixi-base env
exists.)

| Repo file | Target |
|---|---|
| `files/scripts/bootstrap-tailscale.sh` | `/home/hatch/scripts/bootstrap-tailscale.sh` |
| `files/scripts/install-files.sh` | `/home/hatch/scripts/install-files.sh` |
| `files/scripts/doctor.sh` | `/home/hatch/scripts/doctor.sh` |
| `files/hooks/boot-trigger.sh` | `/home/hatch/hooks/scripts/boot-trigger.sh` |
| `files/pixi/setup-pixi.sh` | `/home/hatch/workspace/pixi/setup-pixi.sh` |
| `files/albyhub/setup-albyhub.sh` | `/home/hatch/workspace/albyhub/setup-albyhub.sh` |

With `--with-bridge` (run it only at §11 step 1: the watchdog
of §6 treats a set bridge flag without a running server as a
failure, and may start the server itself before §11 step 4 —
that early start is expected and harmless), the script also installs
`files/scripts/bootstrap-api-bridge.sh` and
`files/hooks/api-bridge.sh`, copies the bridge tool sources
(`bridge-respond`, `bridge-key`, `bridge-session` from
`files/api-bridge/`) to `/home/hatch/bridge/src/` (the copies
the bridge bootstrap links into `/home/hatch/bridge/bin/`,
§11), and creates the bridge autostart flag. With `--with-tailnet-outbound` (only at §12, if the user
asks for that optional module) it also installs
`files/ssh/tailnet.conf` and creates the outbound flag. The core
setup runs neither optional flag.

**Phase C: Pixi:** run `sh ~/workspace/pixi/setup-pixi.sh`
(repo: `files/pixi/setup-pixi.sh`). The script installs the
pinned Pixi release (checksum-verified), creates the base
project at `/home/hatch/pixi-base`, adds the conda-forge
`tailscale` CLI and `tailscaled` daemon packages to its
environment (the *tailscale* package ships only the CLI), and
creates `/home/hatch/bin/tailscale` and
`/home/hatch/bin/tailscaled` as symlinks into that env (§4).
Done when `/home/hatch/bin/tailscale version` prints a version
and the script exits 0. The script starts nothing and stops
nothing. From here on everything about the daemon is as the
guide describes (§7): same userspace mode, statedir, socket
and bootstrap.

If `setup-pixi.sh` stops with a download or checksum error,
nothing was installed by it: report it to the user, and do not
fetch an installer from anywhere else.

**Phase D: boot hook:** register `vm-boot-trigger` exactly as in §6,
dry-run both marker branches, enable it. Done when the hook log shows one
recovery poll followed by short silent polls.

**Phase E: Tailscale:** confirm the recorded policy choice
(step 2 above; under the recommended choice the §7 policy is
saved first), then start the daemon and run `up` exactly as
in §7, and post the full login URL in chat the moment it appears;
never wait for `up` to finish (step 3 above).
Afterwards verify in this order: `BackendState: Running` and
`Online: true`; tag state matching the recorded choice; a
source peer visible in `Peer`; only then `Health: []`. On the
first node in an otherwise empty tailnet, an SSH health
warning is expected until a member device joins, even with a
correct SSH rule: no source peer exists yet. Do not diagnose
SSH policy from Health before a peer is visible, and do not
edit ACLs for it. Peer existence in the netmap is what
matters, not peer online state. With no source peer yet, the
doctor exits 2 with only that warning: that is "setup
complete, awaiting a peer", a finished setup, not a stall.
Compare the first label
of `Self.DNSName` with the saved hostname; if they differ, tell the
user the name the VM actually got, and change nothing on your own.
Done means the user can `ssh root@<hostname>` from their own
device, or, before any member device has joined, doctor exit
2 as above. From then on, reboots self-recover the whole stack; your only
recurring job is not to be surprised by it.


## 1. The machine

- Dedicated Muse Secure VM: 2 CPUs, 7.7 GiB RAM, Ubuntu 24.04.5 LTS, hostname `htch-runtime`, systemd-nspawn cell (PID 1 = systemd 255).
- Commands run as **root (uid 0)**, but the session `HOME` is `/home/hatch`.
- Filesystems: this split drives every design decision:
  - `/home/hatch` = 100 GB btrfs volume (`/dev/mapper/rv`). **Persists across reboots and VM replacement.** Everything durable must live here.
  - `/` = overlay, 7.5 GB, upper layer in `/run/hatch/overlay/upper` (tmpfs). **Everything outside home is wiped on every cell restart**: `/etc`, `/root`, `/tmp`, `/run`.
- Initially nothing listening; no sshd (client only).

## 2. Settings only the user can change (Muse web app or desktop app)

- **Settings > Permissions > Manage permissions > Direct network protocols**, in the Muse web app or the desktop app (which shows the web app; the iPhone and Android apps do not have this screen). Settings opens from the menu icon at the bottom of the left rail. Each protocol is a toggle switch (Outbound SSH; Outgoing email (SMTP); Email mailbox access (IMAP, POP3); Database connections; File transfer (FTP); External DNS lookups; Other TCP connections; Other UDP traffic). Every toggle starts off, which refuses the protocol; on lets the assistant ask for approval per connection, except for External DNS lookups, where on is a standing permission with no per-lookup prompt. Required for this setup, turned on: **Other TCP connections** (the Tailscale control plane and its DERP relays are direct TCP connections) and **External DNS lookups** (tailscaled resolves the control and relay hostnames itself). Not needed: the SMTP, IMAP/POP3, database, and FTP rows. Other UDP traffic cannot succeed through this gateway at all, so it can stay off. Outbound SSH is needed only if the agent itself makes SSH connections (for example, git over SSH).
- Approvals are per single IP:port ("Always allow" covers only that destination). There is **no auto-approve**. Only the user can approve; the agent cannot. Prompt cards attribute the request to "your assistant", the VM has no network identity separate from the agent runtime, so daemon traffic (e.g. tailscaled's) is presented as the agent's. Leaving *Other UDP traffic* off refuses the UDP class (which cannot succeed through this gateway anyway) and shrinks prompt volume; the TCP set (control plane + DERP map) is finite and saturates via per-IP approvals.

## 3. Network/gateway behavior

- All egress funnels through a gateway (fake-IP DNS: public names resolve to 198.18.x.x; gateway at 198.19.0.1:3128, also IPv6 `fd8b:4f84:7d32:99::1`, host `hatch-egress-proxy`). An explicit HTTP proxy is in the agent shell's environment.
- **Direct TLS works only when SNI == the DNS-mapped destination hostname.** Mismatched SNI is killed (EOF). No-SNI and matching-SNI handshakes succeed.
- **UDP is effectively dead** (tailscaled netcheck: "UDP is blocked"). TCP via the explicit proxy CONNECT works broadly.
- Consequence: anything that must receive connections does so over a **persistent outbound TCP/TLS connection** (DERP), never via inbound ports (there are none) and never via UDP.

## 4. Pixi (the Tailscale provider)

- Pixi, pinned (see `setup-pixi.sh`), installed into home
  (`/home/hatch/.pixi`). The script downloads the pinned
  release tarball, verifies its SHA-256, and stops with
  nothing installed on a mismatch. Moving to another release
  means changing `PIXI_VERSION` and `PIXI_TARBALL_SHA256`
  together.
- Base project `/home/hatch/pixi-base` (in home = persistent,
  §1): `pixi.toml` + `pixi.lock` lock the conda-forge
  `tailscale` CLI and `tailscaled` daemon versions; the env
  binaries live in `.pixi/envs/default/bin/`, and
  `/home/hatch/bin/tailscale` + `/home/hatch/bin/tailscaled`
  symlink into it (`setup-pixi.sh` creates those links; there
  is no symlink farm any more).
- No store/xattr machinery: Pixi extracts conda packages
  into home, and nothing registers paths by their xattrs, so
  the platform's taint markers (§10) need no workaround.
  Downloads go through the agent egress proxy, so the §2
  per-connection approvals apply while they run.
- Everything durable is just files in home: the Pixi binary,
  the project + lockfile, and the env itself. Re-running
  `setup-pixi.sh` is idempotent, and `pixi install` in the
  project recreates the env from the lockfile.

## 5. Why not systemd (persistence investigation)

- Boot target is a custom minimal `/etc/systemd/system/default.target` that
  does **not** pull in `multi-user.target`; `WantedBy=multi-user.target`
  services never start.
- Unit files in home + symlinks in `/etc` *are* discovered and run within a
  boot, but the symlinks sit on the ephemeral overlay, gone next boot.
- No user manager in agent sessions; `.bashrc`/`.profile` never fire (shells are `--norc --noprofile`).
- Conclusion: no userspace mechanism gets code running at boot from inside the
  guest. The runtime's saved jobs (crons/hooks) are the only restored layer.

## 6. Boot recovery: the hook (replaced a 1-minute agent cron)

- Hook id **`vm-boot-trigger`**: a runtime-saved automation whose **Bash
  script** (`~/hooks/scripts/boot-trigger.sh`, repo:
  `files/hooks/boot-trigger.sh`) is polled by the runtime every
  **5 s** as plain shell, **no model
  tokens**. Polls consume nothing but a few ms of CPU.
- Boot detection uses a marker trick: the script checks
  `/tmp/.vm-bootstrapped`. `/tmp` is tmpfs, so the marker is gone after
  every restart; the first poll that misses it runs each enabled
  service's bootstrap script directly, writes the marker, and
  goes silent. The binaries all live in home (§1, §4), so there
  is no mount or profile to recreate before they can start.
- Watchdog: with the marker present, every poll also looks for the
  process of each service whose autostart flag is set (tailscaled,
  §7; the bridge server, §11; Alby Hub, §13). If one is not running, the poll runs
  the same bootstraps again. A healthy poll is a file test plus one
  process lookup per enabled service.
- Failure behavior: a recovery counts as failed when an enabled
  service is still not running afterwards. The failure is counted
  and logged to the hook log
  (`~/hooks/logs/vm-boot-trigger.jsonl`), the marker is not written,
  and the next poll retries. The hook never wakes the agent: a
  failing recovery is visible in the log and to the doctor, and
  waking the user about it is not this hook's job.
- An earlier design, a cron waking an agent every minute to run the
  same bootstraps, worked but paid the full agent context per run
  (~1,440/day); it was removed the same day.
- After a reboot the hook resumes polling by itself. Its retries are
  what surface incomplete recovery; the usual failure mode is a
  missing bootstrap script or binary in home, which the failing
  service's `bootstrap.log` names.


**Registration (exact parameters, for recreation):** the definition is a
runtime-saved record (mirror at `~/hooks/definitions/vm-boot-trigger.json`).
This is its final, enabled state; registration itself starts
disabled, and enabling comes after the dry runs below:

```json
{
  "id": "vm-boot-trigger",
  "script_path": "~/hooks/scripts/boot-trigger.sh",
  "prompt": "None.",
  "poll_interval_secs": 5,
  "script_timeout_secs": 240,
  "delivery": {"surface": "main"},
  "enabled": true
}
```

Recreate by: reading the script (repo: `files/hooks/boot-trigger.sh`),
then removing the copy `install-files.sh` placed at
`~/hooks/scripts/boot-trigger.sh` and registering a hook with the
parameters above and that script content. Registration writes the
script file itself; if the installed copy is still there, the
registered script lands at a uniquified path
(`boot-trigger-2.sh`, identical content) instead of the path in
the definition above. The hook starts
disabled; dry-run it twice, marker present and services running →
`silent`; marker absent → `silent` with a "would run the recovery" log
line (dry runs change nothing),
then enabling it and confirming in `~/hooks/logs/vm-boot-trigger.jsonl`
that a live poll recovers and subsequent polls are short silents.
House rules learned here: the script must `source "$HATCH_HOOK_RUNTIME"`,
end with exactly one `silent` decision (this hook never wakes), and
guard state writes behind the `HATCH_HOOK_DRY_RUN` check. Both hook
scripts (this one and the bridge's, §11) also trim the runtime log the
platform keeps for them at `~/hooks/logs/<hook>.jsonl`: the runtime
appends a record for every poll, idle ones included, so each script
rewrites its own log to the newest 2000 lines whenever it passes 5 MB.


## 7. Tailscale

- The platform's built-in `tailscale` (`/opt/hatch/bin/tailscale`) is a
  client-only shim: only up/down/status/ip, no `--ssh`, accepts no inbound.
  It cannot be uninstalled (`/opt/hatch/bin` is platform-owned, read-only)
  and was never connected, so it is simply ignored. Bare `tailscale` still
  resolves to it (PATH order); use `/home/hatch/bin/tailscale`.
- Full upstream **tailscale + tailscaled** installed via Pixi
  (Phase C): the conda-forge `tailscale` and `tailscaled`
  packages in the `/home/hatch/pixi-base` env, with
  `/home/hatch/bin/tailscale[d]` symlinked into it. The version
  follows conda-forge, locked by the project's `pixi.lock`.
- Daemon start (userspace mode; state in home):
  ```
  mkdir -p /run/tailscale
  env -u HTTPS_PROXY -u HTTP_PROXY -u ALL_PROXY \
    -u https_proxy -u http_proxy -u all_proxy \
    setsid /home/hatch/bin/tailscaled --tun=userspace-networking \
      --statedir=/home/hatch/.local/state/tailscale \
      >/home/hatch/.local/state/tailscale/tailscaled.log 2>&1 &
  # Recommended (tagged) choice adds: --advertise-tags=tag:muse
  # No-policy-edit (untagged) choice omits that flag entirely.
  setsid /home/hatch/bin/tailscale up --ssh \
    --hostname="$(cat /home/hatch/.config/vm-tailscale/hostname)" \
    >/home/hatch/.local/state/tailscale/up.log 2>&1 &
  ```
- **Show the login link to the user at once.** `up` keeps running
  until the user approves the login, so it is started in the
  background and must never be waited on. Within a few seconds, read
  the link with
  `/home/hatch/bin/tailscale status --json | grep -oE '"AuthURL": *"[^"]+"'`
  (or from `/home/hatch/.local/state/tailscale/up.log`) and post the
  full link in chat immediately. The user cannot approve a link they
  have not seen, and the login never completes on its own. When the
  user says it is approved, check `BackendState: Running`. If `up.log`
  shows an error instead of a link (for example, the tag is not
  defined), stop and report it.
- Identity follows the recorded choice (§0). Tagged: the node
  joins as `tag:muse`, not as the user, and the policy below
  decides what it can do; `up` fails if the policy does not
  define `tag:muse` yet, which is why the policy edit comes
  first. Untagged: omit `--advertise-tags` and the node joins
  under the user's own identity with the user's access to every
  device on the tailnet, no policy edit needed. Never mix them:
  the flag's presence must match `policy-choice`.
- The hostname is the one the user confirmed in §0, read from
  `/home/hatch/.config/vm-tailscale/hostname`. Several VMs on one
  tailnet each take their own hostname and all carry the same tag,
  so one saved policy covers all of them.
- Networking facts: through the env proxy, control registration fails
  (HTTP 400 via :3128; reset via the :3130 tailnet proxy). **Direct works**,
  hence the proxy env must be removed for the daemon: all six variables,
  `HTTP_PROXY`, `HTTPS_PROXY` and `ALL_PROXY` in upper and lower case.
  With `ALL_PROXY` left in, the daemon's DERP and control-plane
  connections go to the proxy and are dropped, and the node shows
  offline (`Self.Online: false`). Direct UDP is dead, so
  peers are reached via DERP relays over TCP 443. The home relay is the
  region with the lowest measured latency, so it changes over time.
- **Login persistence:** the node key and control-plane registration live
  in `tailscaled.state` inside the statedir above (home = persistent), so
  reboots and daemon restarts reconnect with **no new login**. A fresh login is needed only
  if the statedir is deleted or the node is removed in the admin console.
- `/dev/net/tun` exists and `cap_net_admin` is in the bounding set, so
  kernel-TUN mode might work; it was never needed, userspace mode plus
  DERP covers everything here.
- **Autostart (opt-in):** the boot hook (§6) runs
  `/home/hatch/scripts/bootstrap-tailscale.sh` (repo:
  `files/scripts/bootstrap-tailscale.sh`) directly when the flag
  `/home/hatch/.config/vm-tailscale/autostart` exists, so after a
  reboot it brings tailscaled up and reconnects it
  automatically. The bootstrap starts the Pixi daemon and
  never starts a second daemon beside one that is already
  running. The script is
  idempotent, strips the proxy env itself, uses the statedir above, and
  only logs (never blocks) on trouble; a `NeedsLogin` state still needs a
  human with a browser. The manual command block above remains the
  fallback. Boot-time DERP/probe connection prompts are expected and
  the user approves them. Between reboots, the §6 watchdog restarts
  tailscaled the same way if its process disappears. The script also
  keeps `tailscaled.log` and its own `bootstrap.log` to their newest
  2000 lines once either passes 5 MB.
- Approvals: the daemon's DERP sweeps and probes generate per-IP "wants to
  connect" prompts, one for each relay server address the daemon
  contacts, out of the regions the tailnet's DERP map allows.
  No auto-approve exists. A `derpMap` in the tailnet policy that keeps
  only nearby regions makes the set smaller ("Fewer connection
  prompts" in README.md). Leaving the *Other UDP traffic* toggle off
  silences the UDP class, which can never succeed here anyway.
- **Recommended: the ACL policy.** The whole
  pattern is one idea: **tag:muse is a source only to tag:muse**,
  so Muse VMs can reach each other on port 22 (SSH) and port
  8080 (the §11 bridge), and nothing else on the tailnet, while
  the owner's devices can reach every VM on any port.
  Tailscale enforces this outside the VM, so nothing running on the
  VM can lift it. The policy uses the `acls` syntax of the
  confirmed-working example. An `acls` rule opens the ports; an
  `ssh` rule covers Tailscale
  SSH into the tagged node (network rules alone don't govern it);
  and the policy's `tests` section locks both halves in, Tailscale
  refuses to save the policy if a future edit breaks them. The
  complete example policy is `files/tailscale/policy.jsonc` in this
  repo. It is applied in the Tailscale admin console's policy
  editor by merging the fragments it is made of, so an existing
  policy's rules are never discarded. Wholesale replacement is
  acceptable only after verifying the existing policy is the
  untouched default (allow-all plus the default SSH check rule,
  nothing of the user's own). One thing the merge must
  change: a rule with `"src": ["*"]`, in `acls` or `grants`.
  Tailscale's default allow rule is one, and `*` includes tagged
  devices, so it has to become `"autogroup:member"`; with `*` left
  in place the policy's tests fail and Tailscale refuses the save.
  (The user's step-by-step
  is in the README's Security section.) The doctor (§9) fails a node
  whose tag state does not match the recorded choice.
  Proven necessary vs recommended form, from a fresh-tailnet
  run (2026-12-23): defining `tag:muse` in `tagOwners` is
  necessary (empty owner list `[]` suffices; populating
  owners is not what unblocks a join), and an `ssh` rule
  covering `tag:muse` is necessary for SSH. The split ssh
  entries and `["autogroup:member"]` owners in the example
  are the recommended form, not fixes for the SSH health
  warning: that warning persisted through every policy form
  while the node saw 0 peers and cleared when a member-owned
  peer existed. Exact login error for an undefined tag:
  `backend error: requested tags [tag:muse] are invalid or
  not permitted` in `up.log`; fix is define the tag, then
  regenerate the login link rather than reusing the failed
  one.


## 8. Expected end state (example values; yours will differ)

A finished setup looks like this (example node name and address shown;
expect the same *shape*, not the same values):

- Pixi working (`/home/hatch/bin/tailscale version` prints a version from the pixi-base env).
- Hook `vm-boot-trigger` enabled, polling every 5 s; marker present.
- tailscaled running with autostart enabled (§7); node online, Health
  `[]` (no DERP or ACL warnings), tag state matching the recorded
  choice (`tag:muse` under the recommended choice).
- Platform Tailscale shim: unused, not connected.

This state is asserted mechanically by
`/home/hatch/scripts/doctor.sh` (§9); a fresh setup is done
when the doctor exits 0, or exits 2 with only pending
warnings (awaiting a source peer on a tailnet no member
device has joined yet, or a pre-choice install recording
its policy choice). Report those distinctly: "setup
complete, awaiting a peer" is not "SSH verified from your
device."

## 9. Rebuild checklist (fresh VM or full loss of state)

Home (`/home/hatch`) and all scripts survive VM replacement,
so a rebuild is mostly re-running and verifying. Start with
the doctor: `/home/hatch/scripts/doctor.sh` checks each layer
(layout against the install manifest, pixi-base tailscale
and its `tag:muse` tag, and the bridge/albyhub if enabled) and names the failing
one. `--fix` performs the mechanical repairs (it runs the
services' bootstrap scripts and reinstalls a missing pixi-base
tailscale via `setup-pixi.sh`) and then re-checks.

What the doctor cannot fix, in the order it will matter:

1. Settings > Permissions > Manage permissions > Direct network
   protocols, in the web app or the desktop app: turn on the required
   protocol toggles (§2; user only, the agent cannot).
2. Pixi env gone (the doctor's pixi layer fails): run
   `~/workspace/pixi/setup-pixi.sh`.
3. Hook `vm-boot-trigger` missing (hook definitions are
   runtime-saved state): recreate it from §6 + `files/hooks/`.
4. Node shows NeedsLogin, or the node itself was deleted from
   the tailnet: run the §7 command block, post the login URL in
   chat at once as §7 says, and the user approves it in a browser.
5. The ACL policy lives in the user's Tailscale
   account (server-side) and survives; the doctor's tailscale
   layer confirms Health is `[]` (or only the awaiting-peer
   SSH warning, exit 2) and that the node's tag state
   matches `~/.config/vm-tailscale/policy-choice`. A mismatch is
   rejoined with the command in item 4 (flag per the recorded
   choice), never left as it is. An SSH health warning with no
   peers visible means add a member peer first, not edit ACLs.

## 10. Known quirks: taint markers

Files on the regular filesystems acquire immutable extended
attributes in the `user.hatch_tainted*` family (variants
observed: bare `user.hatch_tainted`, `.n`, `.u`, and the
suffix set differs between boots). Nothing in the current
setup lists or strips xattrs as part of installing: Pixi
extracts conda packages into home, the API Bridge is plain
python files, and Alby Hub is an extracted tarball, so the
markers are simply left alone (§4) and no config or shim is
needed. If a future install step ever fails naming a marker
attribute, report it instead of working around it.

## 11. Optional module: API Bridge (OpenAI-compatible endpoint)

An optional add-on that exposes this VM's Muse agent as an
OpenAI-compatible HTTP endpoint on the tailnet, so programs on the
user's other devices can send chat requests to it. It spends the
user's normal Muse usage (each request is an ordinary agent turn
in a dedicated side chat). That turn is a full agent turn: the
worker follows the instructions in the request, with everything this
VM's agent can do, so an API key is as powerful as chat access to
this agent, and text a client forwards from elsewhere (a web page, a
document) reaches the agent as part of the request. Skip this
section entirely if the user does not want it.

Components (all in this repo):

- `files/api-bridge/`: the server and agent-side tools as plain
  files (`server.py`, `bridge-respond`, `bridge-key`, and
  `bridge-session`, installed as `bridge-reply`, `bridge-next`,
  and `bridge-close`). `install-files.sh --with-bridge` copies
  them to `~/bridge/src/`; the server runs under the system
  `python3` straight from there (standard library only), so no
  package manager is involved.
- `files/scripts/bootstrap-api-bridge.sh`: idempotent starter,
  run by the boot hook (§6) when the flag
  `/home/hatch/.config/vm-api-bridge/autostart` exists, and on
  demand. It ensures the runtime state in `~/bridge/` (job
  queue directories; when the keyring is missing it seeds it
  with the initial API key from `~/bridge/token`, generating a
  random one first if that file is missing too, as described
  under "API keys" below; all of it is runtime state), keeps
  the `~/bridge/bin/` symlinks pointed at the tool copies in
  `~/bridge/src/`, and starts the server if it is not running.
  It runs with umask 077, so the key file, job files, and logs
  are readable by their owner only, and it keeps `server.log`
  and its own `bootstrap.log` to their newest 2000 lines once
  either passes 5 MB.
- `files/hooks/api-bridge.sh`: the poll script for the `api-bridge`
  hook, which claims queued jobs and wakes the bridge's side chat.
  It offers no job while the server process is not running.

How a request flows: the server writes each request as a job file
in `~/bridge/inbox/`; the hook claims it and wakes the side chat;
the worker answers through the bridge tools and the server returns
the completion. A request without a `tools` list is a single
exchange. A request with a `tools` list can become a session: when
the worker's first answer asks for tool calls, it opens a channel
back to the server, and the follow-up requests of the same
exchange (the client's tool results) are handed to that same
worker turn instead of waking the chat again, so only the first
step of a tool loop pays the wake latency. The tools always
execute on the client that sent the request, never on this VM;
the worker directs them by answering with a `tool_calls` envelope
instead of text. At most one session is live at a time: a tools
request that arrives while one is live, and any follow-up that
does not continue the live session (the worker's turn ended, or
the history does not match), is served as a normal one-shot job,
so no exchange can get stuck waiting on a session.

A tool step's envelope may also carry a `reasoning` field: a
short plan statement (one to three sentences) the worker writes
for that step, saying what the calls are for and what it expects
to learn. The server passes it to the client as the message's
`reasoning_content` (and, for a streamed response, as a
reasoning delta ahead of the tool-call delta), which clients
that support the field render as a thinking block. It is the
worker's stated rationale for the step, written as part of its
reply; the bridge has no access to the model's internal
reasoning, and nothing here is that. Plain chat and final
answers carry no reasoning block, and the continuation matcher
ignores reasoning fields entirely, since clients differ on
whether they echo them back.

A request sent after the server starts but before the
`api-bridge` hook is registered queues with no worker until
registration completes; verify only after step 3.

Re-running this section when an "API Bridge" side chat or
`api-bridge` hook already exists: reuse both (the chat id and
hook registration are the state; recreating either orphans
the other). Repeat step 1, then stop the running server only after verifying the pidfile
names the bridge server (the pidfile persists across reboots,
PIDs do not): check
`tr '\0' ' ' < /proc/$(cat ~/.local/state/api-bridge/server.pid)/cmdline`
contains `bridge/src/server.py`, and only then
`kill "$(cat ~/.local/state/api-bridge/server.pid)"`. If it
does not match, kill nothing; the bootstrap will sort out a
stale pidfile on its next run.
Do this before steps 4 and 5: step 1 may have refreshed the
server and tools in `~/bridge/src/`, and the bootstrap will
not replace a server already running, so verification could
pass against the old server while the tools are new. Existing
keys are kept.
Reusing the hook registration also means a changed hook
prompt in a newer release is not picked up; re-register
deliberately when the prompt changes.

Enablement, in order. This section is run only when the user
asks for the bridge, separately from the core setup; do not
offer it as part of the core install, and do not ask the user
to choose a key. The initial key is generated randomly on the
VM (step 2's bootstrap), and the user reads it over SSH.

1. Run `sh files/scripts/install-files.sh --with-bridge`
   from the repo root: it installs the module's two scripts,
   copies the bridge server and tool sources to `~/bridge/src/`
   (without them the bootstrap creates no `~/bridge/bin/` links
   and cannot start the server), and creates its autostart
   flag. If `/home/hatch/bridge/keys.json` already exists, the
   bridge has its keys and recovery keeps them. There is no
   package to install: the server runs under the system
   `python3` straight from `~/bridge/src/`.
2. Create a dedicated side chat for bridge traffic (title it
   "API Bridge") and note its chat id.
3. Register the hook: id `api-bridge`, script
   `~/hooks/scripts/api-bridge.sh`, poll interval 5 s, timeout 30 s,
   delivery `{surface: "side_chat", to: "<the chat id from step 2>"}`,
   and the prompt below. Registration writes the script file itself,
   so first read the copy step 1 installed, then remove it before
   registering; otherwise the registered script lands at a
   uniquified path (`api-bridge-2.sh`, identical content). Dry-run
   it (empty queue: silent), then enable it.
4. Run `/home/hatch/scripts/bootstrap-api-bridge.sh` once to
   start the server.
5. Verify: `curl 127.0.0.1:8080/health` returns `{"status": "ok"}`,
   and an authorized `POST /v1/chat/completions` returns a
   completion. On a first install the header is
   `Authorization: Bearer $(cat ~/bridge/token)`, so the key is
   read by the shell and never printed. On a re-run where
   `initial` was already revoked in favour of named keys,
   `~/bridge/token` is gone by design; verify with a named
   key the user supplies to the shell environment instead,
   and do not treat the missing token file as a failure. From another tailnet device, the base URL is
   `http://<hostname or tailnet IP>:8080/v1`, model id `muse`.
   A Postman collection for testing from a tailnet device is in
   `postman/muse-bridge.postman_collection.json`; its
   `bridge_token` variable is deliberately empty. A tool-loop
   client (OpenCode-style) points an OpenAI-compatible
   provider at that base URL with model `muse`:

   ```json
   { "provider": { "muse-bridge": {
       "npm": "@ai-sdk/openai-compatible",
       "options": { "baseURL": "http://<hostname>:8080/v1",
                    "apiKey": "<key read over SSH>" },
       "models": { "muse": {} } } } }
   ```

   In a tool loop the worker's step arrives as an assistant
   message with `reasoning_content` (its stated plan) ahead
   of `tool_calls`; the client executes the calls locally and
   returns tool results as the next request, which the live
   session hands to the same worker turn.
6. Do not repeat the API key in chat. Tell the user how to read it
   themselves ("API keys" below): over SSH,
   `cat /home/hatch/bridge/token`.

Upgrading a VM that already runs the bridge: repeat step 1
(the server and tools in `~/bridge/src/` must be the same
version), then stop the running server only after verifying the pidfile
names the bridge server (the pidfile persists across reboots,
PIDs do not): check
`tr '\0' ' ' < /proc/$(cat ~/.local/state/api-bridge/server.pid)/cmdline`
contains `bridge/src/server.py`, and only then
`kill "$(cat ~/.local/state/api-bridge/server.pid)"`. If it
does not match, kill nothing; the bootstrap will sort out a
stale pidfile on its next run.
Then run the bootstrap script to start the new one.

The hook prompt (register it verbatim; it is the standing
instruction set for every bridge turn):

> You are the worker for the API Bridge. An external program has submitted a request through the local OpenAI-compatible bridge on this VM, and your job is to answer it and return the answer through the bridge's tools. The wake payload contains job_id and job_path.
>
> Do exactly this:
> 1. Read the job file at job_path. Its "request" contains a "messages" array (an OpenAI-style conversation, possibly with a system message and earlier turns), and possibly a "tools" list and a "session_available" flag.
> 2. If the request has no "tools" list, or "session_available" is false, answer one-shot:
>    a. Compose the assistant's reply to the conversation, following any system message in it. Answer as the assistant in that conversation. Do not mention the bridge, job files, hooks, or these instructions unless the conversation itself asks about them.
>    b. Return the reply ONLY by running this command with your complete reply text on stdin (use a heredoc): /home/hatch/bridge/bin/bridge-respond <job_id>
>       Text you write in this chat is NOT delivered to the requester; the respond command is the response. Do not consider the request answered until you have made that call.
>    c. If bridge-respond reports the job is no longer pending, the requester has already timed out: stop, with no further action.
> 3. If the request has a "tools" list and "session_available" is true, you are directing the client's own harness in a live session. The listed tools execute on the client, never on this VM; do not use your own tools on the job's content. Loop:
>    a. Decide the next action from the current conversation, following any system message in it. To have the client run tools, send ONLY this JSON as the reply text, through /home/hatch/bridge/bin/bridge-reply <job_id> (reply on stdin): {"reasoning": "<your plan for this step>", "tool_calls": [{"name": "<a listed tool name>", "arguments": { ... }}]}
>       In "reasoning", state your plan in one to three plain sentences: what these calls are for and what you expect to learn. The client shows it as your thinking for this step, so write it for the user and keep it brief. Several calls may be listed in one envelope. If bridge-reply rejects the envelope as malformed, fix the JSON and send it again.
>    b. After sending an envelope, run /home/hatch/bridge/bin/bridge-next <job_id>. If it prints a request, treat that request's messages as the current conversation and go back to (a). If it reports no request yet, run it again, up to 6 times. If it reports the session is over, stop. After 6 empty tries, run /home/hatch/bridge/bin/bridge-close <job_id> and stop.
>    c. When no more tool calls are needed, send the final answer as plain text (not JSON) through bridge-reply. That ends the session.
> 4. Handle exactly one job per wake. If the job file no longer exists, do nothing.
> 5. After a successful respond or final reply, end your turn with a one-line note naming the job id you served.

Operation notes: requests are served one at a time (the server
serializes jobs); the server answers 504 after 600 s without a
response; usage fields in responses are zeros (nothing meters
tokens); `stream: true` is answered with a single chunk containing
the full reply, or the full set of tool calls. A session holds
the worker's turn open for the length of a tool loop; a session
the worker stops polling is closed by the worker, and one with
no activity for five minutes expires on the server. The worker
calls the bridge tools by their `~/bridge/bin/` paths; those are
symlinks to the packaged tools, kept current by the bootstrap.
The running server's log is
`~/.local/state/api-bridge/server.log`, with `server.pid` and
`bootstrap.log` beside it; `~/bridge/` itself holds only keys,
job queues, and live session files, no logs.

Limits and recovery: a chat request body over 32 MiB is refused with
413 before any of it is read (`BRIDGE_MAX_BODY`, in bytes, changes
the limit; session calls from the worker's tools have their own
8 MiB limit, `BRIDGE_MAX_SESSION_BODY`), and a request without a
valid `Content-Length` gets 400. A connection that sends nothing for
30 s is dropped. The server listens on every interface by default;
`BRIDGE_BIND` sets another address. When the server starts it
deletes whatever job, answer, and session files an earlier server
process left, since no requester is waiting on them. If the server
process disappears, the §6 watchdog starts it again within a poll
or two. The worker's session tools authenticate to the server with a
per-session secret sent in a request header; the server checks it
before reading the request body and never logs query strings.

### API keys

Clients authenticate with named keys. The bridge starts with
one key, named `initial`; more keys can be added at any time.

**The initial key.** It is generated randomly on the VM when
the bridge first starts. There is no shared, chosen, or
documented default key. It is kept in `~/bridge/token`, with
file permissions 600, the only place the raw value is stored.
On the bridge's first start the bootstrap script creates the
keyring, `~/bridge/keys.json`, registering that value under
the name `initial`. The keyring stores only the key's SHA-256
hash, its name, and its creation date, never a raw key.

Anyone holding a key can use the bridge, with the full power
of chat access to this agent, from any device the Tailscale
policy lets reach port 8080. Under the example policy those
are member devices and other Muse VMs; a key leak to any
of them gives the same opportunity. Add named keys per device and
revoke `initial` once you have, so the key that sat in a file
is no longer valid.

**Getting the initial key.** Read the file on the VM:

    cat /home/hatch/bridge/token

The value it prints is the API key: give it to the client
program as its API key (for example, an OpenAI client's
`apiKey` setting). The user reads it over SSH; the agent does
not repeat it in chat. Anyone with shell access to the VM can
retrieve it the same way until the key is revoked.

**Adding more keys.** Use the packaged `bridge-key` tool
(also linked at `~/bridge/bin/bridge-key`). The tool finds the
keyring through the home directory, so in a shell whose home is
not `/home/hatch` (an SSH login may have another) run it as
`HOME=/home/hatch /home/hatch/bridge/bin/bridge-key ...`:

- `bridge-key add <name>`: create a key and print it once.
  The raw value is stored nowhere, so copy it when it is
  printed.
- `bridge-key list`: show names, dates, and hash prefixes.
- `bridge-key revoke <name>`: remove a key; that client
  receives 401s from then on, and other clients are
  unaffected. If `~/bridge/token` holds the revoked key (the
  key `initial`), the command deletes that file too, so the
  key cannot be seeded back.

A device that should be told apart in the log, or cut off on
its own, gets its own named key. The server reloads `keys.json`
whenever it changes, so changes apply without a restart,
and it logs the key's name with each job
(`job ... queued key=<name>`). That log name is the only
client attribution available: tailscaled runs in userspace
mode here, so every client presents as 127.0.0.1 regardless
of which device connected. The keyring is the only source of
valid keys: if `keys.json` is ever deleted, the server
refuses every request until a keyring exists again. The next
bootstrap run rebuilds it with the single
key `initial`: from `~/bridge/token` when that file still
exists, otherwise from a fresh random key written there
first. A revoked `initial` therefore stays revoked: its
token file was deleted at revoke time, so the rebuild
generates a new key nobody knows until it is read over SSH.
Named keys other than `initial` are gone with the file and are
created again with `bridge-key add`.

## 12. Optional module: outbound tailnet access

Off by default, and not part of the core setup. Under the
recommended §7 policy the VM may reach other Muse VMs, and
this module is what makes that usable from programs on the VM.
Reaching named tailnet devices beyond that also needs a policy
edit allowing exactly those destinations, giving up the
restriction for them. Do not enable it during the core install,
and do not edit the user's policy for them: the policy change
is theirs, in the admin console, and the `tests` in the example
policy will refuse a save that lets `tag:muse` reach the
owner's devices until they change the tests to match what they
intend.

Enablement, in order:

1. The user edits the tailnet policy to name what `tag:muse`
   may reach (a grant with `tag:muse` as source, the intended
   destinations and ports only), and adjusts the policy tests
   to state the new intent. Nothing broader: in particular,
   never a `"*"` source or destination.
2. Run `sh files/scripts/install-files.sh --with-tailnet-outbound`
   from the repo root. It installs
   `files/ssh/tailnet.conf` to `/home/hatch/.ssh/tailnet.conf`
   and creates the flag
   `/home/hatch/.config/vm-tailscale/outbound`.
3. Restart tailscaled so it picks up the local proxies: stop
   the running daemon by exact PID, then run
   `/home/hatch/scripts/bootstrap-tailscale.sh`. The state is
   kept, so no new login is needed. (A daemon started before
   the flag existed has no proxies until it restarts.)
4. Verify from the VM against a destination the policy now
   allows, and against one it does not: the first connects,
   the second still fails. Report both results.

To turn it off again: delete the outbound flag, run
`/home/hatch/scripts/bootstrap-tailscale.sh` once (it removes the
SSH include it wrote), restart tailscaled as in step 3 so the
proxies stop, and have the user remove the `tag:muse` source
grant from the policy. `~/.ssh/tailnet.conf` may be deleted too;
nothing includes it once the flag is off.

How it works:

- **Reaching other tailnet devices from the VM.** Userspace
  mode adds no network interface and no routes, so ordinary
  programs on the VM do not reach the tailnet: the platform's
  DNS answers a tailnet name with an address of its own, and
  traffic to `100.x` addresses goes to the platform gateway.
  Inbound is unaffected (tailscaled hands each incoming
  connection to the local service, which sees it come from
  `127.0.0.1`). With this module on, tailscaled also listens
  on two local proxies, SOCKS5 on `localhost:1055` and HTTP on
  `localhost:1056`, and connections made through them go out
  over the tailnet. Use them per request, for example
  `curl --proxy socks5h://localhost:1055 http://<other-vm>:8080/health`.
  Never set them as the global `HTTP_PROXY` / `HTTPS_PROXY`:
  ordinary internet traffic would then go to the tailnet and
  fail. For raw TCP, `/home/hatch/bin/tailscale nc <host> <port>`
  works too. The policy still decides what the VM may reach.
- **SSH to other tailnet devices from the VM.** Plain `ssh`
  has the same problem, and it reads its settings from root's
  home `/root` (it ignores `HOME`), which does not survive a
  reboot. So this module installs
  `/home/hatch/.ssh/tailnet.conf`, and every run of
  `bootstrap-tailscale.sh` while the outbound flag exists
  makes sure `/etc/ssh/ssh_config.d/tailnet.conf` holds the
  one line `Include /home/hatch/.ssh/tailnet.conf` (`/etc`
  does not survive a reboot either). The settings apply only
  to hosts that `tailscale ip` knows, by short name or `100.x`
  address, and send the connection through `tailscale nc`; a
  full `.ts.net` name goes to the platform's DNS and does not
  match. A host the VM SSHes to should run Tailscale SSH
  (`tailscale set --ssh`), so no SSH keys are needed; the
  policy's `ssh` rules decide who may log in, and as which
  user. As with the proxies, the policy decides what the VM
  may reach.

## 13. Optional module: Alby Hub (Lightning wallet hub)

An optional add-on that runs Alby Hub, a self-custodial
Lightning wallet hub with Nostr Wallet Connect (NWC), on this
VM, so the user's other apps (podcast players, NWC clients)
can hold a small balance here and spend it. Skip this section
entirely if the user does not want it. Do not install it as
part of the core setup, and do not create, unlock, or fund a
wallet: first-run setup is the user's step, with their own
unlock password and recovery words.

Components (all in this repo):

- `files/albyhub/setup-albyhub.sh`: pinned installer for the
  hub binary. There is no in-repo source: it fetches the
  official getAlby/hub server release tarball for Linux x86_64
  (version and hash pinned in the script; the hash is taken
  from the release's signed manifest), verifies it, and
  installs `bin/albyhub` and `lib/libldk_node.so` under
  `/home/hatch/albyhub/`, preserving the layout the binary
  uses to find its library.
- `files/scripts/bootstrap-albyhub.sh`: idempotent starter,
  run by the boot hook (§6) when the flag
  `/home/hatch/.config/vm-albyhub/autostart` exists, and on
  demand. It starts the hub from `/home/hatch/albyhub/bin/albyhub`
  if it is not running, with `HOME=/home/hatch`: the hub keeps
  its wallet database in `$HOME/.local/share/albyhub`, which
  persists, so this is what makes the wallet persistent
  across VM replacement. The wallet and state directories are
  kept mode 700. Logs and the pidfile live in
  `/home/hatch/.local/state/albyhub/`.

Exposure: the hub serves its web UI on port **8081** (8080 is
the API Bridge) and binds all interfaces. First-run setup
requires a setup code: the bootstrap generates one at
`/home/hatch/.local/state/albyhub/setup-code` (mode 600) and
passes it to the hub, so an unconfigured hub cannot be
claimed by whoever reaches it first. The user reads the code
over SSH and enters it in the UI; it is never printed in
chat. Under the
recommended tagged policy, the owner's devices can reach
8081 and other Muse VMs cannot (their rule covers only 22
and 8080); under the no-policy-edit choice, anything on the
tailnet can reach it, and on a multi-member tailnet every
member can unless the policy is narrowed. Programs on the VM
itself, including the agent, can reach the local interface.
This is a hot wallet on a free VM: keep balances small.

Enablement, in order. The setup code protects first-run
setup, but the user should still be ready to complete it
promptly after the hub first starts, and an unconfigured hub
should not be left running longer than needed.

1. Install the hub binary: run
   `sh files/albyhub/setup-albyhub.sh` from the repo root
   (it verifies the pinned tarball checksum and installs
   into `/home/hatch/albyhub/`). The autostart flag does
   not exist yet, so nothing starts.
2. Run `sh files/scripts/install-files.sh --with-albyhub`
   from the repo root: it installs the module's bootstrap
   script. It deliberately does not create the autostart
   flag, so the watchdog cannot start an unconfigured hub
   before the user is ready.
3. Stop and have the user open the SSH tunnel
   (`ssh -L 8081:127.0.0.1:8081 root@<node>`) and confirm
   they are ready to complete first-run setup immediately.
   Do not proceed until they confirm.
4. Only then enable and start:
   `mkdir -p /home/hatch/.config/vm-albyhub && touch /home/hatch/.config/vm-albyhub/autostart && /home/hatch/scripts/bootstrap-albyhub.sh`
5. Verify: `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8081/`
   returns `200`, and `/home/hatch/scripts/doctor.sh`
   passes its albyhub checks (package version, UI response,
   wallet directory mode 700).
6. First-run setup is the user's step, immediately: read
   the setup code over SSH
   (`cat /home/hatch/.local/state/albyhub/setup-code`, not
   in chat), open http://localhost:8081 through the tunnel,
   enter the code when prompted, set a strong
   unlock password, create the wallet, and back up the
   recovery words **off this VM** before funding it. Give
   each Nostr Wallet Connect app the narrowest permissions
   and budget it needs.

Operation:

- Logs: `/home/hatch/.local/state/albyhub/server.log` (the
  hub) and `bootstrap.log` (starts, missing binary). The
  watchdog restarts a crashed hub on its next poll, the
  same as the bridge; a hub that crashes repeatedly will
  show repeated starts in `bootstrap.log`.
- A locked wallet after a restart is expected behavior, not
  a failure: the user unlocks it in the UI. Doctor checks
  only that the UI responds, not that the wallet is
  unlocked or synced.
- Disable: remove the autostart flag
  (`rm /home/hatch/.config/vm-albyhub/autostart`), then stop
  the hub by the pid in
  `/home/hatch/.local/state/albyhub/server.pid` after
  verifying that pid's command line is the hub. The wallet
  state remains in `/home/hatch/.local/share/albyhub` and
  the module can be re-enabled by recreating the flag and
  running the bootstrap (step 4). Doctor warns
  installed-but-not-enabled after an intentional disable;
  that warning is expected, and the bootstrap script should
  stay installed (the manifest records it, so removing it
  reads as layout drift). Removing the package is `rm -rf /home/hatch/albyhub`. Deleting the
  wallet state directory destroys the wallet on this VM;
  only the user decides that, with their recovery words
  backed up first.
- Backup: the recovery words are the wallet backup. A copy
  of `/home/hatch/.local/share/albyhub` is a second,
  VM-local backup; take it only with the hub stopped, and
  treat the copy as wallet material. Restoring is placing
  that directory back (mode 700) before starting the hub.
- Upgrade: stop the hub as under Disable (keep the flag
  removal until the new package is installed), back up the
  state directory, remove `/home/hatch/albyhub`, run
  `setup-albyhub.sh` for the new version and re-run
  `install-files.sh --with-albyhub`, recreate the flag,
  start the hub (step 4), and run
  doctor. Database migrations can make downgrading unsafe;
  the state backup is the rollback path.
- Troubleshooting: "albyhub binary missing" in
  `bootstrap.log` means `setup-albyhub.sh` has not installed it
  (step 1). No UI response with the process running usually
  means the port is taken by something else or the hub is
  still starting; check `server.log`. Doctor failing the
  wallet-directory mode means the bootstrap has not run
  since the directory was created with looser permissions;
  the boot hook reruns the bootstrap within a poll or two.

Version bumps: change `ALBYHUB_VERSION` and
`ALBYHUB_SHA256` in `setup-albyhub.sh` together, taking the
new hash from the target release's signed `manifest.txt` and
verifying the signature before trusting the hash. Check the
release notes for security fixes and database migrations,
then follow the upgrade procedure above.
