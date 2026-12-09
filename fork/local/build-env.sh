# Sourced before every local build (run-locked.sh and local-build.sh do it). NXO_BUILD is where worktrees (wt-*), derived
# data (dd-*) and the shared Cargo target live: an external disk when one is set and writable, else <checkout>/.local.
# Settings, all optional, from the environment or the untracked <checkout>/.local/settings.sh:
#   NXO_EXTERNAL_BUILD_DIR  a folder on an external disk for build output (reached through .local/external, a link
#                           without spaces: Makefiles break on a path with a space)
#   NXO_EXTERNAL_CAP_GB     size cap of the shared Cargo target there (default 200)
#   NXO_INTERNAL_CAP_GB     the cap on the internal disk (default 15)
#   NXO_MIN_FREE_GB         no build on the internal disk with less free (default 30)
#   NXO_GATE_GAME           the title id whose Mac host the install gate builds (default: the last one built here)
nxo_root=${NXO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
[ -f "$nxo_root/.local/settings.sh" ] && source "$nxo_root/.local/settings.sh"
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
mkdir -p "$nxo_root/.local"
nxo_ext=${NXO_EXTERNAL_BUILD_DIR:-}
if [ -n "$nxo_ext" ] && mkdir -p "$nxo_ext" 2> /dev/null && touch "$nxo_ext/.probe" 2> /dev/null && rm -f "$nxo_ext/.probe"; then
    ln -sfn "$nxo_ext" "$nxo_root/.local/external"
    export NXO_BUILD="$nxo_root/.local/external"
    nxo_cap_gb=${NXO_EXTERNAL_CAP_GB:-200}
else
    [ -n "$nxo_ext" ] && echo "build-env: $nxo_ext is not writable here, building on the internal disk"
    export NXO_BUILD="$nxo_root/.local"
    nxo_cap_gb=${NXO_INTERNAL_CAP_GB:-15}
    nxo_free_gb=$(df -g / | awk 'NR==2 {print $4}')
    if [ "$nxo_free_gb" -lt "${NXO_MIN_FREE_GB:-30}" ]; then
        echo "build-env: only $nxo_free_gb GB free (floor ${NXO_MIN_FREE_GB:-30} GB), not building" >&2
        echo EXIT
        exit 3
    fi
fi
export CARGO_TARGET_DIR="$NXO_BUILD/cargo-target"
export CARGO_PROFILE_DEV_DEBUG=line-tables-only
export CARGO_INCREMENTAL=0
mkdir -p "$CARGO_TARGET_DIR"
nxo_target_gb=$(du -sg "$CARGO_TARGET_DIR" 2> /dev/null | awk '{print $1}')
if [ "${nxo_target_gb:-0}" -gt "$nxo_cap_gb" ]; then
    echo "build-env: shared Cargo target is ${nxo_target_gb} GB (cap $nxo_cap_gb GB), wiping it"
    rm -rf "${CARGO_TARGET_DIR:?}"/*
fi
echo "build-env: building in $NXO_BUILD"
