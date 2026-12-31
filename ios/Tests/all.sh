#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./run.sh
./integration.sh
./storage.sh
./sign-in.sh
./widgets.sh
