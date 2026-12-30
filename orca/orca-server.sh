#!/usr/bin/env bash
# Orca server (server-only package) for a multi-user headless Linux host.
# Tested on Ubuntu 24.04 x86_64 only. Rocky/Alma: untested; open each port
# in firewalld yourself and check SELinux (see README.md next to this script).
#
# One shared, read-only install in /opt/orca-server/<version>, with a
# `current` symlink. Each Linux user gets their own systemd user unit,
# own data root (~/.config/orca), own port, and own pairing codes.
# The SSH-managed runtime that desktop Orca installs (~/.orca, ~/.orca-remote)
# is left alone, so SSH targets keep working next to the server.
#
# Admin (sudo):
#   orca-server.sh onboard USER [--vm [ADMIN@]HOST[:PORT]]... [--client-ip IP]... [--expires 30m]
#                    [--push redacted|disabled] [setup options]   # everything for one person
#   orca-server.sh install-binary [--version V] [--sha256 HEX] [--file TARBALL]
#   orca-server.sh setup  USER [--port P] [--interface IF] [--bind IP] [--pairing-address A]
#   orca-server.sh remove USER [--purge]
#   orca-server.sh update [--version V] [--sha256 HEX]   # switch version, restart all
#   orca-server.sh list
#   orca-server.sh pair   USER [--mobile]                # code for that user
#
# Any user, for their own server (no sudo):
#   orca-server.sh pair [--mobile]
#   orca-server.sh devices | revoke DEVICE_ID | status | restart | logs
set -euo pipefail

DEFAULT_VERSION="1.4.310"
DEFAULT_SHA256_X64="3625836afe41d7b28acff6ef5610261963e7de4613a8aeec3dba2ed6f87668ff"
PREFIX="/opt/orca-server"
BIN="$PREFIX/current/bin/orca-ide"
UNIT="orca-serve.service"
PORT_BASE=6800            # port = PORT_BASE + uid - 999  (uid 1000 -> 6801)
LINK="/usr/local/bin/orca-server"
DROPIN="orca-serve.service.d/10-orca-server.conf"

die()  { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }
warn() { echo "warning: $*" >&2; }

need_root() { [ "$(id -u)" -eq 0 ] || die "'$1' must run as root (sudo)"; }

asset_name() {
    case "$(uname -m)" in
        x86_64|amd64)  echo "orca-server-linux-x64.tar.gz" ;;
        aarch64|arm64) echo "orca-server-linux-arm64.tar.gz" ;;
        *) die "unsupported CPU: $(uname -m)" ;;
    esac
}

interface_address() {
    ip -4 -o addr show dev "$1" 2>/dev/null | awk '{split($4,a,"/"); print a[1]; exit}'
}

# The only WireGuard interface if there is one, else the default route's source.
default_address() {
    local ip="" wg
    wg=$(ip -o link show type wireguard 2>/dev/null | awk -F': ' '{print $2}')
    [ "$(wc -w <<<"$wg")" -le 1 ] || die "several WireGuard interfaces ($(echo $wg)); pass --interface"
    [ -z "$wg" ] || ip=$(interface_address "$wg")
    [ -n "$ip" ] || ip=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="src"){print $(i+1); exit}}')
    [ -n "$ip" ] || die "cannot detect an address; pass --pairing-address"
    echo "$ip"
}

user_home() { getent passwd "$1" | cut -d: -f6; }

# Run a command as USER with a working `systemctl --user` (needs linger).
as_user() {
    local user=$1; shift
    local uid home
    uid=$(id -u "$user"); home=$(user_home "$user")
    runuser -u "$user" -- env -i \
        HOME="$home" USER="$user" LOGNAME="$user" SHELL=/bin/bash \
        PATH="$(user_path "$user")" \
        XDG_RUNTIME_DIR="/run/user/$uid" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        ORCA_USER_DATA_PATH="$home/.config/orca" \
        "$@"
}

# The user's interactive PATH (includes nvm/bun set up in ~/.bashrc); the
# service unit copies whatever PATH it sees. Timeout guards against a .bashrc
# that blocks; fall back to the login PATH.
user_path() {
    local home p
    home=$(user_home "$1")
    p=$(runuser -u "$1" -- env -i HOME="$home" USER="$1" TERM=dumb \
        timeout 10 bash -ic 'printf "\n__PATH__=%s\n" "$PATH"' </dev/null 2>/dev/null |
        sed -n 's/^__PATH__=//p' | tail -1 || true)
    [ -n "$p" ] || p=$(runuser -u "$1" -- env -i HOME="$home" USER="$1" bash -lc 'printf %s "$PATH"' 2>/dev/null || true)
    echo "${p:-/usr/local/bin:/usr/bin:/bin}"
}

# ---------------------------------------------------------------- binary

github_sha256() {
    local version=$1 asset=$2
    curl -fsSL "https://api.github.com/repos/stablyai/orca/releases/tags/v$version" |
        python3 -c 'import json,sys; a=[x for x in json.load(sys.stdin)["assets"] if x["name"]==sys.argv[1]]; print(a[0]["digest"].split(":",1)[1] if a and a[0].get("digest") else "")' "$asset"
}

cmd_install_binary() {
    need_root install-binary
    local version=$DEFAULT_VERSION sha="" file=""
    while [ $# -gt 0 ]; do
        case $1 in
            --version) version=${2#v}; shift 2 ;;
            --sha256)  sha=$2; shift 2 ;;
            --file)    file=$(readlink -f "$2" || true); [ -f "$file" ] || die "no such file: $2"; shift 2 ;;
            *) die "unknown option: $1" ;;
        esac
    done
    local asset; asset=$(asset_name)
    if [ -n "$file" ]; then
        # Your own build: the top folder names its version, and its hash keeps two builds of one version apart.
        [ -n "$sha" ] || sha=$(sha256sum "$file" | cut -d' ' -f1)
        version=$(tar -tzf "$file" 2>/dev/null | sed -n '1s#^orca-server-\(.*\)-linux-[a-z0-9]*/.*#\1#p' || true)
        [[ "$version" =~ ^[0-9][0-9A-Za-z.+-]*$ ]] || die "$file is not an orca-server tarball"
        version="$version-${sha:0:8}"
    elif [ -z "$sha" ]; then
        if [ "$version" = "$DEFAULT_VERSION" ] && [ "$asset" = "orca-server-linux-x64.tar.gz" ]; then
            sha=$DEFAULT_SHA256_X64
        else
            info "fetching sha256 for v$version from GitHub"
            sha=$(github_sha256 "$version" "$asset")
            [ -n "$sha" ] || die "no sha256 published for $asset v$version; pass --sha256"
        fi
    fi

    local dest="$PREFIX/$version"
    if [ -x "$dest/bin/orca-ide" ]; then
        info "v$version already installed at $dest"
    else
        install -d -m 0755 "$PREFIX"
        local stage; stage=$(mktemp -d "$PREFIX/.stage.XXXXXX")
        if [ -n "$file" ]; then
            cp -- "$file" "$stage/$asset"
        else
            info "downloading $asset v$version"
            curl -fsSL --retry 2 "https://github.com/stablyai/orca/releases/download/v$version/$asset" -o "$stage/$asset"
        fi
        echo "$sha  $stage/$asset" | sha256sum -c - >/dev/null || die "sha256 mismatch"
        mkdir "$stage/server"
        tar -xzf "$stage/$asset" -C "$stage/server" --strip-components=1 --no-same-owner
        [ -x "$stage/server/bin/orca-ide" ] || die "archive has no bin/orca-ide"
        chown -R root:root "$stage/server"; chmod -R go-w,a+rX "$stage/server"
        mv -T "$stage/server" "$dest"
        rm -rf "$stage"
    fi
    ln -sfn "$version" "$PREFIX/current"
    # A copy, not a symlink: other users can't traverse the admin's home.
    [ "$(readlink -f "$0")" = "$LINK" ] || install -m 0755 "$(readlink -f "$0")" "$LINK"
    info "current -> v$("$BIN" --version)   (command: orca-server)"
}

# ---------------------------------------------------------------- per user

cmd_setup() {
    need_root setup
    local user=${1:-}; [ -n "$user" ] || die "usage: setup USER [--port P] [--interface IF] [--bind IP] [--pairing-address A]"
    shift
    id "$user" >/dev/null 2>&1 || die "no such user: $user"
    local uid; uid=$(id -u "$user")
    local port=$((PORT_BASE + uid - 999)) address="" bind=""
    while [ $# -gt 0 ]; do
        case $1 in
            --port) port=$2; shift 2 ;;
            --interface) address=$(interface_address "$2" || true); [ -n "$address" ] || die "no IPv4 address on $2"; shift 2 ;;
            --bind) bind=$2; shift 2 ;;
            --pairing-address) address=$2; shift 2 ;;
            *) die "unknown option: $1" ;;
        esac
    done
    address=${address:-$(default_address)}
    bind=${bind:-$address}

    [ -x "$BIN" ] || cmd_install_binary

    # Port must be free, unless it's this user's own running server.
    local owner
    owner=$(ss -H -ltnp "sport = :$port" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 || true)
    if [ -n "$owner" ] && [ "$(ps -o user= -p "$owner" | tr -d ' ')" != "$user" ]; then
        die "port $port is used by $(ps -o user=,args= -p "$owner" | cut -c1-80); pass --port"
    fi

    if [ "$(loginctl show-user "$user" -p Linger --value 2>/dev/null)" != "yes" ]; then
        info "enabling linger for $user"
        loginctl enable-linger "$user"
    fi
    local i; for i in $(seq 50); do [ -S "/run/user/$uid/bus" ] && break; sleep 0.2; done
    [ -S "/run/user/$uid/bus" ] || die "user manager for $user did not start"

    info "installing $UNIT for $user  (bind $bind:$port, pairing address $address)"
    as_user "$user" "$BIN" serve service install --command "$BIN" \
        --port "$port" --bind "$bind" --pairing-address "$address" --refuse-public
    as_user "$user" systemctl --user enable --now "$UNIT" >/dev/null 2>&1 || true

    for i in $(seq 60); do
        ss -H -ltn "sport = :$port" | grep -q . && break; sleep 1
    done
    ss -H -ltn "sport = :$port" | grep -q . || die "server for $user is not listening on $port; see: orca-server logs (as $user)"
    info "ready. Pair a phone:  sudo orca-server pair $user --mobile   (or as $user: orca-server pair --mobile)"
}

# ---------------------------------------------------------------- onboard

# One request to USER's running server over its private socket. Prints the result as JSON.
orca_rpc() {
    local user=$1 method=$2 params=$3 timeout=${4:-30}
    as_user "$user" python3 -I -c '
import json, os, socket, sys
method, params, timeout = sys.argv[1], json.loads(sys.argv[2]), float(sys.argv[3])
record = json.load(open(os.path.join(os.environ["ORCA_USER_DATA_PATH"], "orca-runtime.json")))
path = next(t["endpoint"] for t in record["transports"] if t["kind"] == "unix")
s = socket.socket(socket.AF_UNIX)
s.settimeout(timeout)
s.connect(path)
request = {"id": "1", "authToken": record["authToken"], "method": method, "params": params}
s.sendall((json.dumps(request) + "\n").encode())
for line in s.makefile(encoding="utf-8"):
    reply = json.loads(line)
    if "_keepalive" in reply:
        continue
    if not reply.get("ok"):
        sys.exit(reply.get("error", {}).get("message", "request failed"))
    print(json.dumps(reply.get("result")))
    break
else:
    sys.exit("the server closed the connection")
' "$method" "$params" "$timeout"
}

# As the admin who ran sudo, with their own keys and known_hosts: root has neither.
admin_ssh() {
    local admin=${SUDO_USER:-root}
    runuser -u "$admin" -- env -i HOME="$(user_home "$admin")" USER="$admin" LOGNAME="$admin" \
        PATH=/usr/local/bin:/usr/bin:/bin ${SSH_AUTH_SOCK:+SSH_AUTH_SOCK="$SSH_AUTH_SOCK"} \
        ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"
}

has_sudo() { id -nG "$1" | tr ' ' '\n' | grep -qxE 'sudo|wheel|admin'; }

# Splits [ADMIN@]HOST[:PORT] into vm_admin, vm_host and vm_port.
parse_vm() {
    [[ "$1" =~ ^(([a-z_][a-z0-9_.-]*)@)?([A-Za-z0-9][A-Za-z0-9.-]*)(:([0-9]{1,5}))?$ ]] || die "bad --vm: $1 (use [ADMIN@]HOST[:PORT])"
    vm_admin=${BASH_REMATCH[2]:-${SUDO_USER:-root}}; vm_host=${BASH_REMATCH[3]}; vm_port=${BASH_REMATCH[5]:-22}
}

# Runs on the VM as root. Creates the account without sudo, lets KEY in, prints the host keys.
VM_SCRIPT='set -eu
if ! id "$NAME" >/dev/null 2>&1; then useradd -m -s /bin/bash "$NAME"; echo "CREATED"; fi
if id -nG "$NAME" | tr " " "\n" | grep -qxE "sudo|wheel|admin"; then echo "SUDO"; fi
# As the account, so a symlink in its home cannot redirect a root write.
home=$(getent passwd "$NAME" | cut -d: -f6)
runuser -u "$NAME" -- env HOME="$home" KEY="$KEY" sh -c '\''
    set -eu; cd; umask 077; mkdir -p .ssh; touch .ssh/authorized_keys
    grep -qxF "$KEY" .ssh/authorized_keys || printf "%s\n" "$KEY" >> .ssh/authorized_keys
    chmod 700 .ssh; chmod 600 .ssh/authorized_keys'\''
if command -v restorecon >/dev/null 2>&1; then restorecon -R "$home/.ssh" || true; fi
for f in /etc/ssh/ssh_host_*_key.pub; do [ -f "$f" ] && echo "HOSTKEY $(cut -d" " -f1,2 "$f")"; done'

prepare_vm() {
    local user=$1 key=$2 out known
    info "$vm_host: account $user"
    out=$({ printf 'NAME=%q\nKEY=%q\n' "$user" "$key"; printf '%s\n' "$VM_SCRIPT"; } |
        admin_ssh -p "$vm_port" "$vm_admin@$vm_host" 'if [ "$(id -u)" = 0 ]; then exec bash -s; else exec sudo -n bash -s; fi') ||
        die "cannot prepare $vm_host as $vm_admin; it needs your SSH key and sudo without a password (or root)"
    if grep -qx SUDO <<<"$out"; then warn "$user has sudo on $vm_host, so every device they pair has it too"; fi

    # The admin's own login just vouched for this host, so $user need not trust it on first use.
    known="$vm_host"; [ "$vm_port" = 22 ] || known="[$vm_host]:$vm_port"
    sed -n "s/^HOSTKEY /$known /p" <<<"$out" | as_user "$user" bash -c '
        set -eu; umask 077; touch ~/.ssh/known_hosts
        while read -r line; do grep -qxF "$line" ~/.ssh/known_hosts || printf "%s\n" "$line" >> ~/.ssh/known_hosts; done'
    as_user "$user" ssh -o BatchMode=yes -o ConnectTimeout=10 -p "$vm_port" "$user@$vm_host" true </dev/null ||
        die "$user cannot SSH from here to $vm_host"
}

# Saves the VM as an SSH host the user's devices may open, and installs Orca's server on it.
add_vm_to_orca() {
    local user=$1 targets target id label state
    targets=$(orca_rpc "$user" ssh.listEditableTargets null) || die "this Orca version cannot manage SSH hosts from a server"
    id=$(python3 -I -c '
import json, sys
host, port, user = sys.argv[1], int(sys.argv[2]), sys.argv[3]
for t in json.load(sys.stdin)["targets"]:
    if (t["host"], t["port"], t["username"]) == (host, port, user):
        print(t["id"]); break' "$vm_host" "$vm_port" "$user" <<<"$targets")
    if [ -z "$id" ]; then
        label=$vm_host; [[ "$vm_host" =~ ^[0-9.]+$ ]] || label=${vm_host%%.*}
        target=$(python3 -I -c '
import json, sys
label, host, port, user = sys.argv[1:]
print(json.dumps({"target": {"label": label, "host": host, "port": int(port), "username": user, "relayToPairedClients": True}}))' \
            "$label" "$vm_host" "$vm_port" "$user")
        target=$(orca_rpc "$user" ssh.addTarget "$target") ||
            die "Orca $(readlink "$PREFIX/current") did not accept $vm_host; this needs a build whose server can use SSH hosts (see README)"
        id=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)["target"]["id"])' <<<"$target")
    else
        orca_rpc "$user" ssh.setTargetSharing "{\"targetId\":\"$id\",\"shared\":true}" >/dev/null || die "could not share $vm_host"
    fi
    info "$vm_host: installing Orca's server in $user's home there (first time: about a minute)"
    state=$(orca_rpc "$user" ssh.connect "{\"targetId\":\"$id\"}" 300 |
        python3 -I -c 'import json,sys; print((json.load(sys.stdin).get("state") or {}).get("status",""))') || true
    [ "$state" = connected ] || warn "$vm_host is saved but did not connect; open it from Orca to see why"
}

# Lets only the person's own VPN addresses reach their port.
open_firewall() {
    local user=$1 address=$2 port=$3 ip; shift 3
    if [ $# -eq 0 ]; then
        warn "no --client-ip, so the firewall was not changed; port $port must accept only $user's VPN address"
        return
    fi
    for ip in "$@"; do
        if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
            ufw allow proto tcp from "$ip" to "$address" port "$port" comment "orca $user" >/dev/null
        elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
            local rule="rule family=\"ipv4\" source address=\"$ip\" destination address=\"$address\" port port=\"$port\" protocol=\"tcp\" accept"
            firewall-cmd -q --permanent --add-rich-rule="$rule"; firewall-cmd -q --add-rich-rule="$rule"
        else
            warn "no active ufw or firewalld, so every device that can reach $address can reach port $port"
            return
        fi
        info "firewall: $ip may reach $address:$port"
    done
}

cmd_onboard() {
    need_root onboard
    local user=${1:-}; [ -n "$user" ] || die "usage: onboard USER [--vm [ADMIN@]HOST[:PORT]]... [--client-ip IP]... [--expires 30m] [--push redacted|disabled] [setup options]"
    shift
    [[ "$user" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "bad user name: $user"
    local expires=30m push=redacted vm ip key address port
    local -a vms=() ips=() setup=()
    while [ $# -gt 0 ]; do
        [ $# -ge 2 ] || die "$1 needs a value"
        case $1 in
            --vm)        parse_vm "$2"; vms+=("$2") ;;
            --client-ip) [[ "$2" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "bad --client-ip: $2"; ips+=("$2") ;;
            --expires)   expires=$2 ;;
            # "full" would send project names and what agents wrote to the push service.
            --push)      push=$2; [[ "$push" = redacted || "$push" = disabled ]] || die "--push must be redacted or disabled" ;;
            --port|--interface|--bind|--pairing-address) setup+=("$1" "$2") ;;
            *) die "unknown option: $1" ;;
        esac
        shift 2
    done

    if ! id "$user" >/dev/null 2>&1; then info "creating account $user"; useradd -m -s /bin/bash "$user"; fi
    if has_sudo "$user"; then warn "$user has sudo here, so every device they pair has it too"; fi

    if [ ${#vms[@]} -gt 0 ]; then
        command -v ssh-keygen >/dev/null || die "install the OpenSSH client first"
        # No passphrase: a server without a screen has nobody to ask.
        runuser -u "$user" -- env HOME="$(user_home "$user")" bash -c 'set -eu; cd; umask 077; mkdir -p .ssh
            [ -f .ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N "" -C "orca-$1" -f .ssh/id_ed25519' bash "$(hostname -s)" || die "could not create an SSH key for $user"
        key=$(runuser -u "$user" -- cat "$(user_home "$user")/.ssh/id_ed25519.pub")
        [[ "$key" =~ ^ssh-ed25519\ [A-Za-z0-9+/=]+(\ [A-Za-z0-9._@-]*)?$ ]] || die "unexpected public key for $user"
        for vm in "${vms[@]}"; do parse_vm "$vm"; prepare_vm "$user" "$key"; done
    fi

    # Before setup, so the server never runs with Orca's default of sending full content.
    runuser -u "$user" -- env HOME="$(user_home "$user")" bash -c 'set -eu; f=$HOME/.config/systemd/user/$1; mkdir -p "$(dirname "$f")"
        printf "[Service]\nEnvironment=ORCA_MOBILE_PUSH_MODE=%s\n" "$2" > "$f"' bash "$DROPIN" "$push"
    cmd_setup "$user" ${setup[@]+"${setup[@]}"}
    as_user "$user" systemctl --user daemon-reload
    as_user "$user" systemctl --user restart "$UNIT"
    address=$(unit_address "$(user_home "$user")")
    port=$(sed -n 's/.*--port \([0-9]*\).*/\1/p' "$(user_home "$user")/.config/systemd/user/$UNIT" | head -1)
    local i; for i in $(seq 60); do orca_rpc "$user" status.get null 5 >/dev/null 2>&1 && break; sleep 1; done

    for vm in ${vms[@]+"${vms[@]}"}; do parse_vm "$vm"; add_vm_to_orca "$user"; done
    open_firewall "$user" "$address" "$port" ${ips[@]+"${ips[@]}"}

    local -a lifetime=()
    if as_user "$user" "$BIN" pair --help 2>&1 | grep -q -- --expires; then lifetime=(--expires "$expires")
    else warn "this Orca version cannot limit how long a pairing code works; revoke unused ones"; fi
    echo; info "phone: connect WireGuard, then scan this in Orca Mobile"
    cmd_pair "$user" --mobile ${lifetime[@]+"${lifetime[@]}"}
    echo; info "computer: connect WireGuard, then paste this at Add server, or open the web link"
    cmd_pair "$user" ${lifetime[@]+"${lifetime[@]}"}
}

cmd_remove() {
    need_root remove
    local user=${1:-}; [ -n "$user" ] || die "usage: remove USER [--purge]"
    id "$user" >/dev/null 2>&1 || die "no such user: $user"
    local purge=no; [ "${2:-}" = "--purge" ] && purge=yes
    local home; home=$(user_home "$user")
    if [ -S "/run/user/$(id -u "$user")/bus" ]; then
        as_user "$user" "$BIN" serve service uninstall || as_user "$user" systemctl --user disable --now "$UNIT" || true
    fi
    # As the user, so a symlink in their home cannot redirect a root delete.
    runuser -u "$user" -- rm -f -- "$home/.config/systemd/user/$UNIT"
    if [ "$purge" = yes ]; then
        info "deleting $home/.config/orca"
        runuser -u "$user" -- rm -rf -- "$home/.config/orca"
    fi
    info "removed server for $user (linger left as is)"
}

cmd_list() {
    need_root list
    printf '%-10s %-22s %-10s %s\n' USER LISTEN STATE VERSION
    local f user port bind state
    for f in /home/*/.config/systemd/user/$UNIT; do
        [ -f "$f" ] || continue
        user=$(stat -c %U "$f")
        port=$(grep -o -- '--port [0-9]*' "$f" | cut -d' ' -f2)
        bind=$(grep -o -- '--bind [^ ]*' "$f" | cut -d' ' -f2)
        state=$(systemctl --user -M "$user@" is-active "$UNIT" 2>/dev/null || true)
        printf '%-10s %-22s %-10s %s\n' "$user" "$bind:$port" "${state:-unknown}" "$(readlink "$PREFIX/current")"
    done
}

cmd_update() {
    need_root update
    cmd_install_binary "$@"
    local f user
    for f in /home/*/.config/systemd/user/$UNIT; do
        [ -f "$f" ] || continue
        user=$(stat -c %U "$f")
        info "restarting $user"
        systemctl --user -M "$user@" restart "$UNIT" || echo "  (failed for $user)"
    done
}

# Commands a user runs against their own server. Unset the variables an Orca
# SSH terminal sets, or the CLI would talk to the SSH runtime instead.
self_cli() {
    [ -x "$BIN" ] || die "Orca server is not installed; ask an admin: sudo orca-server setup $(id -un)"
    env -u ORCA_RUNTIME_SOURCE_ID -u ORCA_RUNTIME_SOURCE_INCARNATION -u ORCA_RUNTIME_SOURCE_PROFILE_PATH \
        ORCA_USER_DATA_PATH="$HOME/.config/orca" "$BIN" "$@"
}

unit_address() {
    grep -o -- '--pairing-address [^ ]*' "$1/.config/systemd/user/$UNIT" 2>/dev/null | cut -d' ' -f2
}

cmd_pair() {
    if [ "$(id -u)" -eq 0 ] && [ -n "${1:-}" ] && [ "${1#-}" = "$1" ]; then
        local user=$1; shift
        local addr; addr=$(unit_address "$(user_home "$user")")
        [ -n "$addr" ] || die "$user has no Orca server; run: sudo orca-server setup $user"
        as_user "$user" "$BIN" pair "$@" --address "$addr" --environment local
        return
    fi
    local addr
    # Only accounts with the SSH mobile proxy enabled opt into this route.
    if [[ " $* " == *" --mobile "* ]] && [ -L "$HOME/.config/systemd/user/default.target.wants/orca-mobile-ssh.service" ]; then
        XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" systemctl --user is-active --quiet orca-mobile-ssh.service || die "SSH mobile proxy is down"
        # The proxy's fixed port, not the runtime's: that one can change on restart.
        addr=$(sed -n 's/^ExecStart=.*orca-mobile-proxy\.py \([0-9.]*\) \([0-9]*\)$/\1:\2/p' "$HOME/.config/systemd/user/orca-mobile-ssh.service")
        [ -n "$addr" ] || die "orca-mobile-ssh.service has no fixed port; reinstall it (see orca/docs/README.md)"
        env -u ORCA_RUNTIME_SOURCE_ID -u ORCA_RUNTIME_SOURCE_INCARNATION -u ORCA_RUNTIME_SOURCE_PROFILE_PATH \
            -u ORCA_PAIRING_CODE -u ORCA_ENVIRONMENT ORCA_USER_DATA_PATH="$HOME/.orca" \
            "$BIN" pair "$@" --address "$addr" --environment local
        return
    fi
    addr=$(unit_address "$HOME" || true)
    [ -n "$addr" ] || die "you have no Orca server; ask an admin: sudo orca-server setup $(id -un)"
    self_cli pair "$@" --address "$addr" --environment local
}

usage() { sed -n '2,24p' "$(readlink -f "$0")" | sed 's/^# \{0,1\}//'; }

cmd=${1:-help}; [ $# -gt 0 ] && shift
case $cmd in
    install-binary) cmd_install_binary "$@" ;;
    onboard) cmd_onboard "$@" ;;
    setup)   cmd_setup "$@" ;;
    remove)  cmd_remove "$@" ;;
    update)  cmd_update "$@" ;;
    list)    cmd_list ;;
    pair)    cmd_pair "$@" ;;
    devices) self_cli pair devices --environment local ;;
    revoke)  [ -n "${1:-}" ] || die "usage: revoke DEVICE_ID"; self_cli pair revoke "$1" --environment local ;;
    status)  self_cli status --environment local; systemctl --user --no-pager status "$UNIT" | head -5 ;;
    restart) systemctl --user restart "$UNIT" ;;
    logs)    journalctl --user -u "$UNIT" -n 100 --no-pager ;;
    help|-h|--help) usage ;;
    *) usage; exit 1 ;;
esac
