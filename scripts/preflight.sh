#!/usr/bin/env bash
# Vérifie l'environnement du homelab avant le test (macOS). Lecture seule : n'ouvre aucun tunnel, ne modifie rien.
set -uo pipefail

IMAGE="${IMAGE:-pycon-demo/hello-world:0.1.0}"
BASE_IMAGE="python:3.13.18-slim-trixie"
HOST="${HOST:-hello.lab.local}"
MAC_LAN_IP="${MAC_LAN_IP:-$(ipconfig getifaddr en0 2>/dev/null || true)}"
fail=0

ok()  { printf '  \033[32mOK\033[0m   %s\n' "$*"; }
ko()  { printf '  \033[31mKO\033[0m   %s\n' "$*"; fail=1; }
check() { local label=$1; shift; if "$@" >/dev/null 2>&1; then ok "$label"; else ko "$label"; fi; }

echo "Python local (mode dev)"
if [ -x .venv/bin/python ] && .venv/bin/python -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
  ok ".venv : $(.venv/bin/python --version)"
  check "Flask installé dans .venv" .venv/bin/python -c 'import flask'
else
  ko ".venv absent ou Python < 3.10 : python3.13 -m venv .venv (ou toute version >= 3.10) && .venv/bin/pip install -r requirements.txt"
fi

echo "Docker et Kubernetes"
check "Docker Desktop répond" docker info
check "image de base en cache (${BASE_IMAGE})" docker image inspect "${BASE_IMAGE}"
check "image de démo construite (${IMAGE})" docker image inspect "${IMAGE}"
[ "$(kubectl config current-context 2>/dev/null)" = "docker-desktop" ] && ok "contexte kubectl = docker-desktop" || ko "contexte kubectl != docker-desktop"
runtime=$(kubectl get nodes -o jsonpath='{.items[0].status.nodeInfo.containerRuntimeVersion}' 2>/dev/null)
case "$runtime" in
  docker://*) ok "runtime du nœud ${runtime} : images Docker locales visibles par Kubernetes" ;;
  *) ko "runtime du nœud '${runtime}' : passer par le registre Nexus (README, Dépannage)" ;;
esac
programmed=$(kubectl -n default get gateway main-gateway -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}' 2>/dev/null)
[ "$programmed" = "True" ] && ok "Gateway main-gateway Programmed" || ko "Gateway main-gateway non programmée"
[ -n "$(kubectl -n envoy-gateway-system get svc -o name -l gateway.envoyproxy.io/owning-gateway-name=main-gateway,gateway.envoyproxy.io/owning-gateway-namespace=default 2>/dev/null)" ] \
  && ok "Service Envoy de main-gateway trouvé" || ko "Service Envoy de main-gateway introuvable"
if lsof -nP -iTCP:8000 -sTCP:LISTEN >/dev/null 2>&1; then ko "port 8000 déjà occupé : $(lsof -nP -iTCP:8000 -sTCP:LISTEN | awk 'NR==2{print $1}')"; else ok "port 8000 libre"; fi

echo "Réseau et DNS"
[ -n "$MAC_LAN_IP" ] && ok "IP LAN du Mac : ${MAC_LAN_IP}" || ko "IP LAN introuvable (en0) : exportez MAC_LAN_IP"
if [ -n "$MAC_LAN_IP" ]; then
  answer=$(dig +short +time=2 +tries=1 @"$MAC_LAN_IP" "$HOST" A 2>/dev/null | tail -1)
  [ "$answer" = "$MAC_LAN_IP" ] && ok "Technitium (@${MAC_LAN_IP}) : ${HOST} -> ${answer}" \
    || ko "Technitium (@${MAC_LAN_IP}) : ${HOST} -> '${answer:-aucune réponse}' (attendu ${MAC_LAN_IP})"
fi

echo "ngrok"
check "agent ngrok installé" ngrok version
check "configuration ngrok valide (authtoken configuré)" ngrok config check

exit "$fail"
