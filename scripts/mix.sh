#!/usr/bin/env bash
# Runs mix inside the pinned Elixir image. Elixir/Erlang are not needed on the host.
# Usage: scripts/mix.sh test | scripts/mix.sh format | scripts/mix.sh deps.get
set -euo pipefail

cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-seleto-notifications}"
export HOST_UID="$(id -u)" HOST_GID="$(id -g)"

compose=(docker compose --profile tools)

"${compose[@]}" up -d --wait postgres >/dev/null
"${compose[@]}" run --rm --no-deps --user root mix chown -R "${HOST_UID}:${HOST_GID}" /mix
# A fresh cache volume has no Hex, rebar or deps yet; bootstrap them once.
"${compose[@]}" run --rm --no-deps mix sh -c \
  'test -d "$MIX_HOME/archives" || { mix local.hex --force && mix local.rebar --force; }; mix deps.get >/dev/null'
exec "${compose[@]}" run --rm --no-deps mix mix "$@"
