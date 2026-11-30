#!/usr/bin/env bash
# Crée ou met à jour l'enregistrement A hello.lab.local -> IP LAN du Mac dans Technitium.
# Le token API n'est jamais écrit dans le dépôt : il est lu depuis l'environnement.
#   export TECHNITIUM_TOKEN=...            # Technitium > Administration > Sessions > Create Token
#   export MAC_LAN_IP=$(ipconfig getifaddr en0)
#   ./scripts/technitium-dns.sh
set -euo pipefail

: "${TECHNITIUM_TOKEN:?exportez TECHNITIUM_TOKEN (token API Technitium)}"
: "${MAC_LAN_IP:?exportez MAC_LAN_IP, par exemple: export MAC_LAN_IP=\$(ipconfig getifaddr en0)}"
TECHNITIUM_URL="${TECHNITIUM_URL:-http://127.0.0.1:5380}"
TECHNITIUM_DNS="${TECHNITIUM_DNS:-127.0.0.1}"
ZONE="${ZONE:-lab.local}"
RECORD="${RECORD:-hello.${ZONE}}"

api() {
  local endpoint=$1; shift
  local body
  body=$(curl -fsS --get "${TECHNITIUM_URL}/api/${endpoint}" \
    --data-urlencode "token=${TECHNITIUM_TOKEN}" "$@")
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(0 if d.get("status")=="ok" else (print(d.get("errorMessage", d), file=sys.stderr) or 1))' "$body"
}

if [ -z "$(dig +short @"${TECHNITIUM_DNS}" "${ZONE}" SOA)" ]; then
  echo "Zone ${ZONE} absente : création (Primary)"
  api zones/create --data-urlencode "zone=${ZONE}" --data-urlencode "type=Primary"
fi

echo "A ${RECORD} -> ${MAC_LAN_IP}"
api zones/records/add \
  --data-urlencode "zone=${ZONE}" \
  --data-urlencode "domain=${RECORD}" \
  --data-urlencode "type=A" \
  --data-urlencode "ttl=60" \
  --data-urlencode "overwrite=true" \
  --data-urlencode "ipAddress=${MAC_LAN_IP}"

echo "Vérification via l'IP LAN (comme le fera un téléphone) :"
dig +short @"${MAC_LAN_IP}" "${RECORD}" A
