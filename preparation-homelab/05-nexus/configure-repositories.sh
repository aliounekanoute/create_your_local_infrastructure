#!/usr/bin/env bash
# Configure Nexus pour le homelab via l'API REST (idempotent : les dépôts existants sont conservés).
#   - active le realm "Docker Bearer Token" (docker login et pulls anonymes)
#   - active l'accès anonyme en lecture
#   - crée docker-hosted (8082), docker-proxy (Docker Hub), docker-group (8083) et pypi-proxy
# Usage :
#   read -rs NEXUS_PASSWORD && export NEXUS_PASSWORD     # mot de passe admin, jamais dans un fichier
#   ./configure-repositories.sh
set -euo pipefail

NEXUS_URL="${NEXUS_URL:-https://nexus.lab.local}"
NEXUS_USER="${NEXUS_USER:-admin}"
: "${NEXUS_PASSWORD:?exportez NEXUS_PASSWORD (read -rs NEXUS_PASSWORD && export NEXUS_PASSWORD)}"
CACERT="${CACERT:-$(mkcert -CAROOT 2>/dev/null || true)/rootCA.pem}"

curl_args=(-fsS -u "${NEXUS_USER}:${NEXUS_PASSWORD}" -H "Content-Type: application/json")
[ -f "$CACERT" ] && curl_args+=(--cacert "$CACERT")

api() {   # api METHODE /chemin [corps-json]
  if [ $# -ge 3 ]; then curl "${curl_args[@]}" -X "$1" "${NEXUS_URL}/service/rest$2" --data "$3"
  else curl "${curl_args[@]}" -X "$1" "${NEXUS_URL}/service/rest$2"; fi
}

create_repo() {   # create_repo nom format/type corps-json
  if curl "${curl_args[@]}" -o /dev/null "${NEXUS_URL}/service/rest/v1/repositories/$1" 2>/dev/null; then
    echo "= $1 existe déjà"
  else
    api POST "/v1/repositories/$2" "$3" && echo "+ $1 créé"
  fi
}

echo "Realms actifs"
realms=$(api GET /v1/security/realms/active)
realms=$(python3 -c 'import json,sys; r=json.loads(sys.argv[1]); r += [] if "DockerToken" in r else ["DockerToken"]; print(json.dumps(r))' "$realms")
api PUT /v1/security/realms/active "$realms" && echo "  $realms"

echo "Accès anonyme en lecture"
anon=$(api GET /v1/security/anonymous)
anon=$(python3 -c 'import json,sys; a=json.loads(sys.argv[1]); a["enabled"]=True; print(json.dumps(a))' "$anon")
api PUT /v1/security/anonymous "$anon" >/dev/null && echo "  activé"

echo "Dépôts"
create_repo docker-hosted docker/hosted '{
  "name": "docker-hosted", "online": true,
  "storage": {"blobStoreName": "default", "strictContentTypeValidation": true, "writePolicy": "ALLOW"},
  "docker": {"v1Enabled": false, "forceBasicAuth": false, "httpPort": 8082}
}'
create_repo docker-proxy docker/proxy '{
  "name": "docker-proxy", "online": true,
  "storage": {"blobStoreName": "default", "strictContentTypeValidation": true},
  "docker": {"v1Enabled": false, "forceBasicAuth": false},
  "dockerProxy": {"indexType": "HUB"},
  "proxy": {"remoteUrl": "https://registry-1.docker.io", "contentMaxAge": 1440, "metadataMaxAge": 1440},
  "negativeCache": {"enabled": true, "timeToLive": 1440},
  "httpClient": {"blocked": false, "autoBlock": true}
}'
create_repo docker-group docker/group '{
  "name": "docker-group", "online": true,
  "storage": {"blobStoreName": "default", "strictContentTypeValidation": true},
  "group": {"memberNames": ["docker-hosted", "docker-proxy"]},
  "docker": {"v1Enabled": false, "forceBasicAuth": false, "httpPort": 8083}
}'
create_repo pypi-proxy pypi/proxy '{
  "name": "pypi-proxy", "online": true,
  "storage": {"blobStoreName": "default", "strictContentTypeValidation": true},
  "proxy": {"remoteUrl": "https://pypi.org", "contentMaxAge": 1440, "metadataMaxAge": 1440},
  "negativeCache": {"enabled": true, "timeToLive": 1440},
  "httpClient": {"blocked": false, "autoBlock": true}
}'

echo "Dépôts présents :"
api GET /v1/repositories | python3 -c 'import json,sys; [print("  ", r["name"], r["format"], r["type"]) for r in json.load(sys.stdin)]'
