#!/bin/sh
set -e

[ "$TARGETARCH" = "arm" ] || exit 0

cat <<'EOF' > /usr/local/lib/magpie-bun-shim.mjs
import fsp from "node:fs/promises";
import { spawn, spawnSync } from "node:child_process";

if (!globalThis.Bun) {
  globalThis.Bun = {
    version: "1.4.2",
    env: process.env,
    sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
    file(p) {
      const path = p instanceof URL ? p : String(p);
      return {
        path,
        text: () => fsp.readFile(path, "utf8"),
        json: async () => JSON.parse(await fsp.readFile(path, "utf8")),
        bytes: async () => new Uint8Array(await fsp.readFile(path)),
        arrayBuffer: async () => (await fsp.readFile(path)).buffer,
        exists: () => fsp.access(path).then(() => true, () => false),
      };
    },
    async write(dest, data) {
      const path = typeof dest === "string" || dest instanceof URL ? dest : dest?.path;
      const buf = data instanceof Response ? Buffer.from(await data.arrayBuffer()) : data;
      await fsp.writeFile(path, buf);
      return Buffer.byteLength(buf);
    },
    spawn(cmd, opts = {}) {
      const [bin, ...args] = Array.isArray(cmd) ? cmd : [cmd];
      return spawn(bin, args, { stdio: "pipe", ...opts });
    },
    spawnSync(cmd, opts = {}) {
      const [bin, ...args] = Array.isArray(cmd) ? cmd : [cmd];
      return spawnSync(bin, args, { stdio: "pipe", ...opts });
    },
  };
}
EOF

cat <<'EOF' > /usr/local/bin/magpie-bun-node
#!/bin/sh
set -e

export NPM_CONFIG_CACHE="${NPM_CONFIG_CACHE:-/tmp/.npm}"
[ -n "$BUN_CONFIG_REGISTRY" ] && [ -z "$NPM_CONFIG_REGISTRY" ] && export NPM_CONFIG_REGISTRY="$BUN_CONFIG_REGISTRY"

case "$1" in
  --version|-v)
    echo "1.4.2"
    exit 0
    ;;
  run)
    shift
    if [ "$1" = "--preload" ]; then
      preload="$2"
      shift 2
      exec node --import /usr/local/lib/magpie-bun-shim.mjs --import "file://$preload" "$@"
    fi
    exec node --import /usr/local/lib/magpie-bun-shim.mjs "$@"
    ;;
  add)
    shift
    exec npm install --ignore-scripts --no-audit --no-fund "$@"
    ;;
  remove)
    shift
    exec npm uninstall --no-audit --no-fund "$@"
    ;;
  update)
    shift
    exec npm update --ignore-scripts --no-audit --no-fund "$@"
    ;;
  *)
    exec node --import /usr/local/lib/magpie-bun-shim.mjs "$@"
    ;;
esac
EOF

chmod +x /usr/local/bin/magpie-bun-node
mv /magpie /magpie-bin

cat <<'EOF' > /magpie
#!/bin/sh
export MAGPIE_BUN=/usr/local/bin/magpie-bun-node
exec /magpie-bin "$@"
EOF

chmod +x /magpie