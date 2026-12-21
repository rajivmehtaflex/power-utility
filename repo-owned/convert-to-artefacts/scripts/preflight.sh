#!/bin/sh
# Inventory only. Run on the actual build host, from the intended project directory.
# Arguments describe capabilities selected by the agent. They are never commands to run.
set -eu
export LC_ALL=C
usage() {
    printf '%s\n' 'Usage: sh preflight.sh [host|web|three|blender|godot|media|fonts|audio|cmd:NAME] ...' \
        'Default: host. Exit 0 inventory complete, 1 required command missing, 2 bad argument.' \
        'Use cmd:NAME to check additional required executables. A found command still needs a functional test.'
}
case ${1-} in -h|--help) usage; exit 0;; esac
for item do
    case $item in
        host|web|three|blender|godot|media|fonts|audio) ;;
        cmd:*) name=${item#cmd:}
            case $name in ''|-*|*[!A-Za-z0-9_.+-]*) usage >&2; exit 2;; esac ;;
        *) usage >&2; exit 2 ;;
    esac
done
emit() { printf '%s\t%s\t%s\n' "$1" "$2" "$3"; }
has() { command -v "$1" >/dev/null 2>&1; }
missing=0
seen=' '
check() {
    case "$seen" in *" $1:$2 "*) return;; esac
    seen="$seen$1:$2 "
    if has "$2"; then emit "$1" "$2" found
    else
        emit "$1" "$2" missing
        if [ "$1" = required ]; then missing=1; fi
    fi
}
field() {
    if [ -r "$2" ]; then
        value=
        IFS= read -r value < "$2" || :
        emit host "$1" "${value:-unknown}"
    fi
}
os=$(uname -s 2>/dev/null || printf unknown)
emit host os "$os"
emit host arch "$(uname -m 2>/dev/null || printf unknown)"
emit host kernel "$(uname -r 2>/dev/null || printf unknown)"
emit host cpus "$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || printf unknown)"
if [ -w . ]; then emit host project_writable yes; else emit host project_writable no; fi
if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then emit host display_hint set; else emit host display_hint unset; fi
if [ "$(id -u 2>/dev/null || printf unknown)" = 0 ]; then emit host privilege root; else emit host privilege unprivileged_or_unknown; fi
if has awk && has df; then
    free=$(df -Pk . 2>/dev/null | awk 'NR==2 {print $4}')
    emit host project_free_KiB "${free:-unknown}"
else emit host project_free_KiB unknown; fi
if [ "$os" = Linux ]; then
    if [ -r /etc/os-release ]; then
        while IFS='=' read -r key value; do
            case $key in ID|VERSION_ID|ID_LIKE) emit host "$key" "$value";; esac
        done < /etc/os-release
    fi
    if [ -r /proc/meminfo ] && has awk; then
        awk '/^Mem(Total|Available):/ {printf "host\t%s_KiB\t%s\n",substr($1,1,length($1)-1),$2}' /proc/meminfo
    else emit host memory unknown; fi
    field cgroup_memory_max_bytes /sys/fs/cgroup/memory.max
    field cgroup_cpu_quota_period /sys/fs/cgroup/cpu.max
    gpu=unconfirmed
    for device in /dev/dri/renderD* /dev/nvidia[0-9]* /dev/kfd /dev/dxg; do
        if [ -e "$device" ]; then
            gpu=present
            if [ -r "$device" ] && [ -w "$device" ]; then emit gpu "$device" accessible_hint
            else emit gpu "$device" restricted; fi
        fi
    done
    emit host gpu_nodes "$gpu"
    for driver in /sys/class/drm/card*/device/driver; do
        if [ -L "$driver" ] && has readlink; then
            target=$(readlink "$driver" 2>/dev/null || :)
            emit gpu kernel_driver "${target##*/}"
        fi
    done
    field nvidia_driver /sys/module/nvidia/version
    for t in nvidia-smi rocminfo vulkaninfo eglinfo glxinfo; do check diagnostic "$t"; done
elif [ "$os" = Darwin ]; then
    emit host memory_bytes "$(sysctl -n hw.memsize 2>/dev/null || printf unknown)"
fi
for t in apt-get dnf yum zypper pacman apk brew; do
    if has "$t"; then emit manager "$t" found; fi
done
for f in package.json package-lock.json yarn.lock pnpm-lock.yaml bun.lock bun.lockb pyproject.toml requirements.txt project.godot; do
    if [ -f "$f" ]; then emit project "$f" present; fi
done
for item do
    case $item in
        web|three)
            for t in node npm pnpm yarn bun chromium chromium-browser google-chrome firefox; do check candidate "$t"; done
            for pkg in three vite playwright @playwright/test; do
                if [ -r "node_modules/$pkg/package.json" ]; then emit local_module "$pkg" manifest_found
                else emit local_module "$pkg" unresolved; fi
            done ;;
        blender) check required blender ;;
        godot) if has godot4; then check required godot4; else check required godot; fi ;;
        media) check required ffmpeg; check required ffprobe ;;
        fonts) check candidate fc-match; check candidate fc-list ;;
        audio) for t in ffmpeg ffprobe sox sndfile-info; do check candidate "$t"; done ;;
        cmd:*) check required "${item#cmd:}" ;;
    esac
done
exit "$missing"
