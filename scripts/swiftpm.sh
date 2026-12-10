#!/bin/bash
# SwiftPM records the plugin compiler's environment on disk. Start it with
# just the toolchain paths, locale and opt-in DockDeck test settings.
set -eo pipefail
build_env=("HOME=$HOME" "PATH=$PATH")
for name in TMPDIR CFFIXED_USER_HOME DEVELOPER_DIR SDKROOT TOOLCHAINS CLANG_MODULE_CACHE_PATH \
    LANG LC_ALL USER LOGNAME SHELL TERM DOCKDECK_UI_GALLERY_DIR DOCKDECK_DEBUG \
    DOCKDECK_LIVE_GITHUB_TEST DOCKDECK_LIVE_CLAUDE_USAGE DOCKDECK_LIVE_ANTIGRAVITY_USAGE \
    DOCKDECK_LIVE_CLI_CHECKS DOCKDECK_MEASURE_METRICS; do
    if [[ -n ${!name} ]]; then build_env+=("$name=${!name}"); fi
done
exec /usr/bin/env -i "${build_env[@]}" /usr/bin/swift "$@"
