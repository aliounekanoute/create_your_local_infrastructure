# 5. Nexus Repository (Community Edition)

Nexus sert de **registre Docker privé** pour le homelab, plus deux caches :

- **Registre privé** (`docker-hosted`) : les images du homelab, dont l'image de la démo. C'est aussi
  le registre de repli si le cluster ne voit pas les images locales.
- **Cache Docker Hub** (`docker-proxy`) : chaque image n'est téléchargée qu'une fois, ce qui évite
  la limite de pulls de Docker Hub.
- **Cache PyPI** (`pypi-proxy`) : installations `pip` plus rapides, même sur un réseau lent.

Prérequis : [4. Gateway API](../04-gateway-api/README.md), et les enregistrements DNS `nexus`,
`docker-hosted` et `docker-group` de l'[étape 3](../03-technitium/README.md).

| Nom (HTTPS via la Gateway) | Port Nexus | Usage |
|----------------------------|-----------|-------|
| `https://nexus.lab.local` | 8081 | interface web, API, PyPI |
| `docker-hosted.lab.local` | 8082 | `docker push` (et pull) des images du homelab |
| `docker-group.lab.local` | 8083 | `docker pull` : images du homelab + cache Docker Hub |

Les ports Docker sont **8082** et **8083**, et non 5000 : sur macOS, AirPlay occupe déjà le port 5000.

**Limites de la Community Edition** : 40 000 composants et 100 000 requêtes par jour. Au-delà,
Nexus suspend l'ajout de nouveaux composants. C'est largement suffisant pour un homelab.

**Ressources** : prévoyez environ 3 Go de RAM pour Nexus. Le premier démarrage prend 2 à 3 minutes.

## Choisir une variante

| Variante | Quand la choisir |
|----------|------------------|
| **A. Docker** | le plus simple : un conteneur sur la machine du homelab |
| **B. Kubernetes** | tout est géré au même endroit que la démo, avec `kubectl` |
| **C. Serveur Linux** | Nexus reste disponible quand le Mac est éteint ; plusieurs machines le partagent |

Dans les trois cas, l'accès passe par la même Gateway et les mêmes routes
([gateway/httproutes.yaml](gateway/httproutes.yaml)).

### A. Nexus sous Docker

```bash
docker compose -f docker/compose.yaml up -d
# IP de la machine hôte vue depuis les conteneurs et les Pods (192.168.65.254 sous Docker Desktop)
export NEXUS_IP=$(docker run --rm busybox:1.36 nslookup host.docker.internal | awk '/^Address/ {a=$2} END {print a}')
sed "s/NEXUS_IP/$NEXUS_IP/" gateway/service-externe.yaml | kubectl apply -f -
kubectl apply -f gateway/httproutes.yaml
```
Mot de passe initial : `docker exec nexus cat /nexus-data/admin.password`

### B. Nexus dans le cluster Kubernetes

```bash
kubectl apply -f kubernetes/nexus.yaml
kubectl -n nexus rollout status statefulset/nexus --timeout=10m
kubectl apply -f gateway/httproutes.yaml
```
Mot de passe initial : `kubectl -n nexus exec nexus-0 -- cat /nexus-data/admin.password`

### C. Nexus sur un serveur Linux (service systemd)

Sur le serveur (toute distribution avec systemd, x86_64 ou ARM64). L'archive embarque son JDK :
```bash
VERSION=3.95.0-07
ARCH=x86_64                     # ou aarch_64 (avec un tiret bas) pour un serveur ARM
cd /tmp && curl -fLO https://download.sonatype.com/nexus/3/nexus-$VERSION-linux-$ARCH.tar.gz
echo "$(curl -fsSL https://download.sonatype.com/nexus/3/nexus-$VERSION-linux-$ARCH.tar.gz.sha256)  nexus-$VERSION-linux-$ARCH.tar.gz" | sha256sum -c -

sudo useradd --system --no-create-home --shell /usr/sbin/nologin nexus
sudo mkdir -p /opt/sonatype && sudo tar xzf nexus-$VERSION-linux-$ARCH.tar.gz -C /opt/sonatype
sudo ln -sfn /opt/sonatype/nexus-$VERSION /opt/sonatype/nexus
echo 'run_as_user="nexus"' | sudo tee /opt/sonatype/nexus/bin/nexus.rc
# Optionnel, petit serveur : heap à 1 Go au lieu de 2,7 Go
sudo sed -i -e 's/^-Xms.*/-Xms1024m/' -e 's/^-Xmx.*/-Xmx1024m/' /opt/sonatype/nexus/bin/nexus.vmoptions
sudo chown -R nexus:nexus /opt/sonatype/nexus-$VERSION /opt/sonatype/sonatype-work

sudo cp nexus.service /etc/systemd/system/nexus.service      # linux/nexus.service de ce dépôt, copié sur le serveur
sudo systemctl daemon-reload && sudo systemctl enable --now nexus
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8081/service/rest/v1/status   # 200 après 2-3 min
```
Ouvrez les ports 8081, 8082 et 8083 **depuis la machine du homelab seulement**, par exemple
`sudo ufw allow from <IP_DU_MAC> to any port 8081:8083 proto tcp`.

Mot de passe initial : `sudo cat /opt/sonatype/sonatype-work/nexus3/admin.password`

Sur la machine du homelab, pointez la Gateway vers le serveur :
```bash
export NEXUS_IP=<IP_DU_SERVEUR>
sed "s/NEXUS_IP/$NEXUS_IP/" gateway/service-externe.yaml | kubectl apply -f -
kubectl apply -f gateway/httproutes.yaml
```

## Première connexion (toutes variantes)

1. Ouvrez <https://nexus.lab.local>, puis **Sign in** avec `admin` et le mot de passe initial.
2. Suivez l'assistant : choisissez un nouveau mot de passe, acceptez les conditions de la Community
   Edition si elles sont proposées, et activez l'accès anonyme.
3. Créez les dépôts et activez le realm Docker :
   ```bash
   read -rs NEXUS_PASSWORD && export NEXUS_PASSWORD          # nouveau mot de passe admin
   ./configure-repositories.sh
   ```
   Attendu : `+ docker-hosted créé`, `+ docker-proxy créé`, `+ docker-group créé`, `+ pypi-proxy créé`.
   Le script peut être relancé : les dépôts existants sont conservés.

## Utiliser

```bash
# Docker : pull via le groupe (cache Docker Hub), push vers le dépôt hosted
docker pull docker-group.lab.local/library/busybox:1.36
docker login docker-hosted.lab.local                       # compte Nexus
docker tag pycon-demo/hello-world:0.1.0 docker-hosted.lab.local/pycon-demo/hello-world:0.1.0
docker push docker-hosted.lab.local/pycon-demo/hello-world:0.1.0

# Kubernetes : pull anonyme, sans imagePullSecret
kubectl -n pycon-demo set image deploy/hello-world hello-world=docker-group.lab.local/pycon-demo/hello-world:0.1.0

# pip via le cache PyPI (pip ne lit pas le trousseau système : on lui passe la CA mkcert)
pip install --index-url https://nexus.lab.local/repository/pypi-proxy/simple \
  --cert "$(mkcert -CAROOT)/rootCA.pem" flask
```

## Vérifier

```bash
kubectl -n nexus get httproute                  # nexus, docker-hosted, docker-group
curl -s -o /dev/null -w '%{http_code}\n' https://nexus.lab.local/service/rest/v1/status    # 200
curl -s -o /dev/null -w '%{http_code}\n' https://docker-group.lab.local/v2/                 # 401 : le registre Docker répond
docker pull docker-group.lab.local/library/busybox:1.36                                     # Downloaded / up to date
```

## Dépannage

- **`503` ou `upstream connect error`** : Nexus démarre encore (comptez 2 à 3 minutes), ou
  l'EndpointSlice pointe vers une mauvaise IP (`kubectl -n nexus get endpointslice -o wide`).
- **`404` de la Gateway** : la route n'est pas rattachée. Vérifiez son `status` et le nom DNS.
- **`x509: certificate signed by unknown authority`** : voir l'étape 4 (`mkcert -install` puis
  redémarrage de Docker Desktop).
- **`toomanyrequests` via `docker-proxy`** : Nexus tire Docker Hub anonymement. Ajoutez vos
  identifiants Docker Hub dans **docker-proxy → HTTP → Authentication**.
- **`unauthorized` en push** : lancez `docker login docker-hosted.lab.local`, et vérifiez que le realm
  « Docker Bearer Token » est actif (**Security → Realms**).

Étape suivante : [6. ngrok](../06-ngrok/README.md).
