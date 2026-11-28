#!/usr/bin/env bash
set -euo pipefail
qemu="$(brew --prefix bigsaltyfishes/qemu-virgl/qemu-virgl)/bin/qemu-system-x86_64"
"$qemu" --version
accels=$("$qemu" -accel help)
[[ "$accels" == *tcg* ]]
netdevs=$("$qemu" -netdev help 2>&1)
printf '%s\n' "$netdevs" | grep -Eq '^[[:space:]]*user[[:space:]]*$'
devices=$("$qemu" -device help 2>&1)
[[ "$devices" == *virtio-gpu-gl-pci* ]]
props=$("$qemu" -device virtio-gpu-gl-pci,help 2>&1)
for prop in venus blob hostmem; do
  [[ "$props" == *"$prop="* ]]
done
links=$(otool -L "$qemu")
[[ "$links" == *libepoxy.0.dylib* && "$links" == *libvirglrenderer.1.dylib* ]]
# As in the upstream aarch64 smoke test, use EGL headless on CI, not Cocoa.
# No -S: allow the firmware and device initialization to run.
log=$(mktemp)
pid=''
cleanup() {
  if [[ -n "$pid" ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -f "$log"
}
trap cleanup EXIT
"$qemu" -machine q35 -accel tcg -cpu max -m 512M \
  -nodefaults -device virtio-gpu-gl-pci -display egl-headless,gl=es \
  -netdev user,id=net0 -device virtio-net-pci,netdev=net0 \
  -monitor none -serial none >"$log" 2>&1 &
pid=$!
sleep 5
if ! kill -0 "$pid" 2>/dev/null; then
  cat "$log" >&2
  exit 1
fi
if grep -qiE 'failed to (load|open)|No such file|incompatible with the GL context' "$log"; then
  cat "$log" >&2
  exit 1
fi
cat "$log"
echo 'x86_64 TCG / SLIRP / EGL smoke test passed'
