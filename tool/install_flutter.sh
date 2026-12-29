#!/usr/bin/env bash
# Installs the Flutter version named in FLUTTER_VERSION for a GitHub Actions job.
set -euo pipefail
archive="flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/$archive" | tar xJ -C "$RUNNER_TEMP"
echo "$RUNNER_TEMP/flutter/bin" >> "$GITHUB_PATH"
"$RUNNER_TEMP/flutter/bin/flutter" config --no-analytics
