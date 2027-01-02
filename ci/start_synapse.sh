#!/usr/bin/env bash
# Starts a throwaway Synapse on localhost:8008 and fills it with fake bridged chats, and answers like the bridges' bots.
# The passwords here only ever exist on that temporary server.
set -euxo pipefail  # The trace shows which step was slow when the build gives up waiting.
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:?usage: start_synapse.sh <empty work dir>}
mkdir -p "$dir" && cd "$dir"

python3 -m venv venv
venv/bin/pip install --quiet "matrix-synapse==1.167.1"
venv/bin/python -m synapse.app.homeserver --server-name localhost --config-path homeserver.yaml \
  --generate-config --report-stats=no >/dev/null
cat >> homeserver.yaml <<'YAML'
trusted_key_servers: []
bcrypt_rounds: 4
rc_message: {per_second: 1000, burst_count: 1000}
rc_registration: {per_second: 1000, burst_count: 1000}
rc_login:
  address: {per_second: 1000, burst_count: 1000}
  account: {per_second: 1000, burst_count: 1000}
  failed_attempts: {per_second: 1000, burst_count: 1000}
rc_room_creation: {per_second: 1000, burst_count: 1000}
rc_joins: {local: {per_second: 1000, burst_count: 1000}}
rc_invites: {per_user: {per_second: 1000, burst_count: 1000}, per_room: {per_second: 1000, burst_count: 1000}}
YAML
nohup venv/bin/python -m synapse.app.homeserver --config-path homeserver.yaml > synapse.out 2>&1 &
echo $! > synapse.pid
for _ in $(seq 60); do
  curl -fs http://localhost:8008/health >/dev/null && break
  sleep 1
done
curl -fsS http://localhost:8008/health || { tail -50 synapse.out; exit 1; }

python3 "$here/seed.py"
nohup python3 "$here/bot.py" > bot.out 2>&1 &
echo $! > bot.pid
