#!/usr/bin/env bash
# Starts a throwaway Synapse on localhost:8008 and fills it with fake bridged chats.
# The passwords here only ever exist on that temporary server.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:?usage: start_synapse.sh <empty work dir>}
mkdir -p "$dir" && cd "$dir"

python3 -m venv venv
venv/bin/pip install --quiet "matrix-synapse==1.167.1"
venv/bin/python -m synapse.app.homeserver --server-name localhost --config-path homeserver.yaml \
  --generate-config --report-stats=no >/dev/null
cat >> homeserver.yaml <<'YAML'
trusted_key_servers: []
rc_message: {per_second: 1000, burst_count: 1000}
rc_registration: {per_second: 1000, burst_count: 1000}
rc_login:
  address: {per_second: 1000, burst_count: 1000}
  account: {per_second: 1000, burst_count: 1000}
  failed_attempts: {per_second: 1000, burst_count: 1000}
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

# Four at a time: each registration spends most of its time starting Python.
printf '%s\n' demo sam whatsappbot whatsapp_1 instagrambot instagram_1 messengerbot messenger_1 messenger_2 \
  whatsapp_2 whatsapp_3 |
  xargs -P 4 -I{} venv/bin/register_new_matrix_user -c homeserver.yaml -u {} -p {}-password --no-admin http://localhost:8008 >/dev/null
python3 "$here/seed.py"
