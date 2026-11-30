# Construire son propre cloud, du homelab à Internet

Un projet minimal pour **tester votre homelab de bout en bout**. Une petite application Flask qui
affiche « Hello world » traverse une à une les couches d'un cloud personnel :

```
Python local → image Docker → Pod Kubernetes → Gateway (Envoy) → nom DNS local (Technitium) → Internet (ngrok)
```

Si la page s'affiche à chaque étape, la couche correspondante fonctionne. À la fin, voici les deux
chemins obtenus :

```
LAN      : navigateur → hello.lab.local (Technitium) → machine :8000 (port-forward)
           → main-gateway (Envoy, Gateway API) → HTTPRoute → Service hello-world → Pod Flask
Internet : téléphone → URL HTTPS ngrok → agent ngrok (Host réécrit en hello.lab.local)
           → 127.0.0.1:8000 → même Gateway → même Service → même Pod
```

Ce projet est né d'une démonstration à la PyCon Senegambia 2026.

## Prérequis

1. **L'environnement du homelab**, installé dans l'ordre avec le guide
   [preparation-homelab/](preparation-homelab/README.md) : Docker Desktop, Kubernetes, Technitium,
   Gateway API, Nexus (optionnel) et ngrok.
2. **Python 3.10 ou plus** (3.13 recommandé, comme dans l'image). Le Python 3.9 livré avec macOS ne
   suffit pas : `brew install python@3.13`.
3. **Outils en ligne de commande** : `git`, `curl`, `dig`, `lsof` et `python3`. Ils sont fournis avec
   macOS. Sous Debian ou Ubuntu : `sudo apt install git curl dnsutils lsof python3`.

| Système | Statut |
|---------|--------|
| **macOS** (Apple Silicon) | testé de bout en bout ; les commandes de ce README sont écrites pour lui |
| **Linux** avec Docker Desktop | à adapter : les équivalents des commandes macOS sont en commentaire. `scripts/preflight.sh` est propre à macOS (`ipconfig`). |
| **Windows** | non testé. Les scripts sont en bash : lancez-les depuis WSL 2 et adaptez les commandes réseau. |

## Contenu du dépôt

| Chemin | Rôle |
|--------|------|
| `app/main.py` | application Flask : `GET /` (page « Hello world ») et `GET /healthz` (`{"status":"ok"}`) |
| `tests/` | tests `unittest` des deux routes |
| `requirements.txt` | dépendances épinglées (Flask, Gunicorn…) |
| `Dockerfile` | image `python:3.13.18-slim-trixie`, utilisateur non root, Gunicorn sur le port 8000 |
| `k8s/` | namespace `pycon-demo`, Deployment, Service et HTTPRoute `hello-world` |
| `ngrok/traffic-policy.yml` | réécrit le Host public en `hello.lab.local` |
| `scripts/preflight.sh` | vérifie l'environnement, en lecture seule |
| `scripts/technitium-dns.sh` | crée l'enregistrement DNS `hello.lab.local` |
| `preparation-homelab/` | guide d'installation du homelab |

## Tester votre homelab

### 0. Préparer

```bash
git clone <url-de-ce-depot> && cd <dossier-du-depot>
PY=python3.13                     # ou python3.12, python3.11… : toute version >= 3.10
"$PY" -c 'import sys; assert sys.version_info >= (3, 10), "Python %s < 3.10" % sys.version.split()[0]' \
  && "$PY" -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python -m unittest -v

# Image de base. En cas de limite Docker Hub (toomanyrequests), elle est retirée du cache Nexus ;
# le miroir Google sert de dernier recours.
docker pull python:3.13.18-slim-trixie \
  || { docker pull docker-group.lab.local/library/python:3.13.18-slim-trixie \
       && docker tag docker-group.lab.local/library/python:3.13.18-slim-trixie python:3.13.18-slim-trixie; } \
  || { docker pull mirror.gcr.io/library/python:3.13.18-slim-trixie \
       && docker tag mirror.gcr.io/library/python:3.13.18-slim-trixie python:3.13.18-slim-trixie; }

./scripts/preflight.sh            # macOS
```
**Attendu :**
- `Ran 2 tests … OK` ;
- `preflight.sh` en OK partout, sauf deux contrôles normaux à ce stade : l'image de démo, construite
  à l'étape 2, et le DNS `hello.lab.local`, créé à l'étape 4.

Avec Nexus installé, pip peut passer par son cache PyPI : ajoutez
`--index-url https://nexus.lab.local/repository/pypi-proxy/simple --cert "$(mkcert -CAROOT)/rootCA.pem"`.

### 1. Python en local, en mode développement

```bash
source .venv/bin/activate
flask --app app.main run --debug --port 8000
```
**Attendu :** `Debug mode: on` et `Running on http://127.0.0.1:8000`. <http://127.0.0.1:8000>
affiche « Hello world » et <http://127.0.0.1:8000/healthz> affiche `"status": "ok"`.

**Ce que ça valide :** le code et ses dépendances. Le serveur de dev recharge le code à chaque
modification, mais il n'est pas fait pour la production : dans le conteneur, c'est Gunicorn qui sert
l'application. Arrêtez avec **Ctrl+C**.

### 2. Docker : construire et lancer l'image

```bash
docker build -t pycon-demo/hello-world:0.1.0 .
docker run -d --rm --name hello-local -p 127.0.0.1:8000:8000 pycon-demo/hello-world:0.1.0
curl -s http://127.0.0.1:8000/healthz         # {"status":"ok"}
open http://127.0.0.1:8000                    # Linux : xdg-open
docker stop hello-local                       # libère le port 8000 pour la suite
```
**Ce que ça valide :** l'image se construit et Gunicorn la sert sous un utilisateur non root
(`docker run --rm pycon-demo/hello-world:0.1.0 id` affiche `uid=10001`).

### 3. Kubernetes : déployer l'état souhaité

```bash
kubectl config use-context docker-desktop
kubectl apply -f k8s/
kubectl -n pycon-demo rollout status deploy/hello-world --timeout=90s
kubectl -n pycon-demo get pods,svc,httproute -o wide
curl -s --resolve hello.lab.local:443:127.0.0.1 https://hello.lab.local/healthz   # {"status":"ok"}
```
**Attendu :**
- `successfully rolled out` ;
- 1 Pod `1/1 Running`, un Service `ClusterIP 8000/TCP` et l'HTTPRoute `hello.lab.local` ;
- `{"status":"ok"}` renvoyé par la Gateway en HTTPS.

**Ce que ça valide :**
- **L'image :** l'image locale est visible par le cluster
  (`kubectl -n pycon-demo get events | grep -i pulled` affiche `already present on machine`).
- **Les sondes :** les sondes `/healthz` passent.
- **La Gateway :** elle route `hello.lab.local` vers le Service.

Docker fabrique l'image. Kubernetes l'exécute et maintient l'état décrit dans les YAML. Pour le constater,
supprimez le Pod et regardez-le revenir :
```bash
kubectl -n pycon-demo delete pod -l app.kubernetes.io/name=hello-world
kubectl -n pycon-demo get pods -w             # nouveau Pod Running en quelques secondes ; Ctrl+C
```

### 4. LAN : ouvrir l'application par son nom (Technitium)

Créez l'enregistrement `hello.lab.local` vers l'IP LAN de la machine, pour que les autres appareils
du réseau puissent l'utiliser. Le token API se crée à
l'[étape 3 de la préparation](preparation-homelab/03-technitium/README.md).
```bash
export MAC_LAN_IP=$(ipconfig getifaddr en0)          # Linux : hostname -I | awk '{print $1}'
read -rs TECHNITIUM_TOKEN && export TECHNITIUM_TOKEN
./scripts/technitium-dns.sh
dig +short @"$MAC_LAN_IP" hello.lab.local            # l'IP LAN, pas 127.0.0.1
```
L'IP LAN change avec le réseau : relancez le script quand vous changez de Wi-Fi.

Ensuite, dans un **second terminal, à laisser ouvert**, exposez la Gateway sur le port 8000, en local
et sur l'IP LAN :
```bash
export MAC_LAN_IP=$(ipconfig getifaddr en0)
GW_SVC=$(kubectl -n envoy-gateway-system get svc -o name \
  -l gateway.envoyproxy.io/owning-gateway-name=main-gateway,gateway.envoyproxy.io/owning-gateway-namespace=default)
kubectl -n envoy-gateway-system port-forward --address 127.0.0.1,"$MAC_LAN_IP" "$GW_SVC" 8000:80
```
**Attendu :** `Forwarding from 127.0.0.1:8000 -> 10080` et `Forwarding from <IP LAN>:8000 -> 10080`.
Au premier lancement, macOS peut demander d'autoriser les connexions entrantes pour `kubectl` :
acceptez.

Vérifiez depuis la machine, puis depuis un autre appareil du réseau dont le DNS est réglé sur l'IP LAN
de la machine :
```bash
curl -s http://hello.lab.local:8000/healthz          # {"status":"ok"} via la Gateway
```
Sur l'autre appareil, ouvrez `http://hello.lab.local:8000`. **Attendu :** « Hello world ».

**Ce que ça valide :** la résolution DNS locale et l'accès à la Gateway depuis le LAN.

### 5. Internet : la même page en HTTPS via ngrok

Dans un **troisième terminal, à laisser ouvert**, avec le domaine fixe de votre compte ngrok
([étape 6 de la préparation](preparation-homelab/06-ngrok/README.md)) :
```bash
export NGROK_URL=https://<votre-domaine>.ngrok-free.dev
ngrok http 127.0.0.1:8000 --traffic-policy-file ngrok/traffic-policy.yml --url "$NGROK_URL"
```
**Attendu :** `Forwarding https://<votre-domaine>.ngrok-free.dev -> http://127.0.0.1:8000`.

Ouvrez l'URL depuis un téléphone **en données mobiles, Wi-Fi coupé**, pour sortir vraiment de votre
réseau. **Attendu :** « Hello world » en HTTPS, et la requête `GET /` qui apparaît dans le terminal
ngrok. `kubectl -n pycon-demo logs -f deploy/hello-world` montre la même requête arriver dans le Pod.

Sur le plan gratuit, ngrok affiche d'abord une page d'avertissement aux navigateurs. Touchez
**Visit Site** : un cookie la masque ensuite 7 jours pour ce domaine.

**Ce que ça valide :** l'accès public, sans ouvrir de port sur la box. Ce tunnel rend l'application
accessible à tout Internet : arrêtez-le (**Ctrl+C**) dès la fin du test.

## Dépannage

**`404` de la Gateway.** La Gateway route par nom et n'accepte que `*.lab.local`. Une IP brute ou un
autre Host reçoit 404. Pour tester par l'IP LAN tout en gardant le nom :
```bash
curl -s --resolve hello.lab.local:8000:"$MAC_LAN_IP" http://hello.lab.local:8000/ | grep -m1 -o 'Hello world'
```
Avec ngrok, un 404 signifie que la Traffic Policy n'est pas chargée (option `--traffic-policy-file`).

**Le DNS local ne répond pas sur un appareil.** `.local` passe souvent par mDNS sur les appareils
Apple. Pour ouvrir l'application par IP dans un navigateur, sans passer par la Gateway, lancez dans
un autre terminal :
```bash
kubectl -n pycon-demo port-forward --address 127.0.0.1,"$MAC_LAN_IP" svc/hello-world 8001:8000
```
Ouvrez ensuite `http://<IP LAN>:8001`.

**Pas de réseau.** La Gateway reste joignable en HTTPS sur la machine elle-même, sans port-forward :
```bash
curl -s --resolve hello.lab.local:443:127.0.0.1 https://hello.lab.local/ | grep -m1 -o 'Hello world'
```
Pour l'ouvrir dans le navigateur de la machine, pointez temporairement le nom vers `127.0.0.1`, puis
ouvrez <https://hello.lab.local> :
```bash
MAC_LAN_IP=127.0.0.1 ./scripts/technitium-dns.sh
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder        # macOS : vide le cache DNS
```

**Pod en `ErrImagePull` ou `ErrImageNeverPull`.** Le cluster ne voit pas les images locales (par
exemple en type kind). Passez par le registre Nexus
([étape 5 de la préparation](preparation-homelab/05-nexus/README.md)). Le pull est anonyme, donc
aucun `imagePullSecret` n'est nécessaire :
```bash
docker login docker-hosted.lab.local
docker tag pycon-demo/hello-world:0.1.0 docker-hosted.lab.local/pycon-demo/hello-world:0.1.0
docker push docker-hosted.lab.local/pycon-demo/hello-world:0.1.0
kubectl -n pycon-demo set image deploy/hello-world hello-world=docker-group.lab.local/pycon-demo/hello-world:0.1.0
kubectl -n pycon-demo rollout status deploy/hello-world --timeout=90s
```

**`address already in use` sur le port 8000.** Un conteneur ou un port-forward le garde encore :
`docker ps | grep 8000` ou `lsof -nP -iTCP:8000 -sTCP:LISTEN`.

## Nettoyage

```bash
# Ctrl+C dans les terminaux ngrok et port-forward, ou, s'ils ont été fermés :
pkill -f 'ngrok http 127.0.0.1:8000' ; pkill -f 'port-forward.*(main-gateway|svc/hello-world)'
kubectl delete namespace pycon-demo --wait
docker image rm pycon-demo/hello-world:0.1.0
```
Supprimez aussi l'enregistrement `hello.lab.local` dans Technitium (**Zones → lab.local**) s'il ne
sert plus. Pour retirer tout le homelab (Gateway, mkcert, Technitium, Nexus, ngrok, Docker Desktop),
suivez le guide de [désinstallation](preparation-homelab/07-desinstallation/README.md).

## Adapter à votre homelab

Si votre domaine, votre Gateway ou vos noms diffèrent, modifiez ces quelques endroits :

| Élément | Fichier |
|---------|---------|
| nom `hello.lab.local` | `k8s/30-httproute.yaml` (`hostnames`), `ngrok/traffic-policy.yml` (`host`), variables `ZONE` et `RECORD` de `scripts/technitium-dns.sh` |
| Gateway (`main-gateway`, namespace `default`) | `parentRefs` de `k8s/30-httproute.yaml`, libellés `GW_SVC` de l'étape 4 |
| image (`pycon-demo/hello-world:0.1.0`) | `k8s/10-deployment.yaml` et commandes `docker build` |
