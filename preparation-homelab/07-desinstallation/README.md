# 7. Désinstaller le homelab

Retire ce qui a été installé aux étapes 1 à 6, **dans l'ordre inverse**. Chaque étape est
indépendante : arrêtez-vous à celle qui vous convient pour garder le reste. Lancez les commandes
depuis ce dossier. Retour à l'[index](../README.md).

> **Raccourci Kubernetes** : **Docker Desktop → Kubernetes → Reset cluster** efface en une fois tous
> les objets du cluster : projet de test, Nexus en variante B, Gateway, Envoy Gateway et ses CRD.
> Vous pouvez alors passer directement à « Autorité de certification mkcert ».

## Projet de test

```bash
pkill -f 'ngrok http 127.0.0.1:8000' ; pkill -f 'port-forward.*(main-gateway|svc/hello-world)'
kubectl delete namespace pycon-demo --ignore-not-found
docker image rm pycon-demo/hello-world:0.1.0 python:3.13.18-slim-trixie
rm -rf ../../.venv
```

## 6. ngrok

1. Révoquez l'authtoken dans <https://dashboard.ngrok.com/authtokens>.
2. Supprimez la configuration locale et l'agent :
   ```bash
   ngrok config check                                        # affiche le chemin du fichier
   rm "$HOME/Library/Application Support/ngrok/ngrok.yml"    # Linux : rm ~/.config/ngrok/ngrok.yml
   brew uninstall ngrok                                      # Linux : sudo apt remove ngrok ; Windows : winget uninstall ngrok
   ```

## 5. Nexus

**Supprime les images et paquets stockés dans Nexus.**
```bash
docker logout docker-hosted.lab.local
# Variante A (Docker) : -v supprime aussi le volume de données
docker compose -f ../05-nexus/docker/compose.yaml down -v
# Variante B (Kubernetes) : supprime aussi le volume persistant (PVC)
kubectl delete -f ../05-nexus/kubernetes/nexus.yaml --ignore-not-found
# Toutes variantes : routes, Service et EndpointSlice
kubectl delete namespace nexus --ignore-not-found
```
**Variante C**, sur le serveur Linux :
```bash
sudo systemctl disable --now nexus
sudo rm /etc/systemd/system/nexus.service && sudo systemctl daemon-reload
sudo rm -rf /opt/sonatype          # programme et données (sonatype-work)
sudo userdel nexus
```
Retirez aussi la règle de pare-feu ouverte pour les ports 8081 à 8083.

## 4. Gateway API et Envoy Gateway

Supprimez la Gateway **avant** Envoy Gateway. Son contrôleur retire alors le proxy Envoy et le
Service LoadBalancer qu'il avait créés.
```bash
kubectl delete -f ../04-gateway-api/gateway.yaml --ignore-not-found
kubectl -n default delete secret lab-local-tls --ignore-not-found
kubectl -n envoy-gateway-system get deploy                 # attendre qu'il ne reste que envoy-gateway
helm uninstall eg -n envoy-gateway-system
kubectl delete namespace envoy-gateway-system
```
Helm ne supprime pas les CRD installées par un chart. Supprimez-les seulement si **aucune autre
application** du cluster n'utilise la Gateway API, car cette commande efface toutes les Gateway et
HTTPRoute du cluster :
```bash
kubectl get crd -o name | grep -E 'gateway\.networking\.k8s\.io|gateway\.networking\.x-k8s\.io|gateway\.envoyproxy\.io' \
  | xargs kubectl delete
```

## Autorité de certification mkcert

Cette CA a peut-être servi à d'autres projets. Ne la supprimez que si elle n'a été créée que pour le
homelab.
```bash
mkcert -uninstall                       # retire la CA des magasins de confiance (système, Firefox)
rm -rf "$(mkcert -CAROOT)"              # supprime la CA et sa clé privée
rm -rf ~/.docker/certs.d/docker-hosted.lab.local ~/.docker/certs.d/docker-group.lab.local   # Docker Desktop Linux
brew uninstall mkcert nss helm          # optionnel
```
Redémarrez ensuite Docker Desktop pour qu'il oublie la CA.

## 3. Technitium

Rendez d'abord à chaque appareil son DNS automatique : sans Technitium, un appareil qui pointe encore
vers lui ne résout plus aucun nom.

**macOS**
```bash
sudo networksetup -setdnsservers Wi-Fi empty        # même nom d'interface qu'à l'installation
brew services stop technitium-dns
brew uninstall technitium-dns && brew autoremove     # autoremove : dépendances inutilisées (dotnet…)
rm -rf "$(brew --prefix)/etc/technitium-dns"         # zones et configuration
```

**Linux**
```bash
curl -sSL https://download.technitium.com/dns/uninstall.sh | sudo bash
```
Ce script supprime le service `dns.service` et son utilisateur. Il restaure `/etc/resolv.conf`
depuis la sauvegarde de l'installation (sinon `8.8.8.8` et `1.1.1.1`), réactive `systemd-resolved`
et remet NetworkManager en `dns=default`.

**Windows** : désinstallez Technitium DNS Server depuis **Paramètres → Applications**, puis rendez son
DNS automatique à l'interface (PowerShell en administrateur) :
`Set-DnsClientServerAddress -InterfaceAlias "Wi-Fi" -ResetServerAddresses`.

**Autres appareils du LAN** : repassez le DNS en automatique. Si vous aviez modifié le DNS distribué
par la box, remettez sa valeur d'origine.

## 2. Kubernetes

Dans Docker Desktop : **Kubernetes → Reset cluster** pour vider le cluster, ou arrêtez Kubernetes pour
le désactiver. L'arrêt supprime les conteneurs du cluster.

## 1. Docker Desktop

Supprime toutes les images, tous les conteneurs et tous les volumes Docker de la machine.

- **macOS** : `/Applications/Docker.app/Contents/MacOS/uninstall`, ou l'icône **Troubleshoot →
  Uninstall** dans Docker Desktop. Supprimez ensuite `~/.docker` si vous ne gardez aucune
  configuration Docker.
- **Windows** : **Paramètres → Applications → Docker Desktop → Désinstaller**.
- **Linux (Ubuntu)** : `sudo apt remove docker-desktop`.

La liste complète des fichiers restants, selon le système, se trouve sur
<https://docs.docker.com/desktop/uninstall/>.

## Vérifier

```bash
scutil --dns | grep -m2 nameserver          # macOS : plus de 127.0.0.1
kubectl get ns 2>/dev/null | grep -E 'pycon-demo|nexus|envoy-gateway-system'   # rien
lsof -nP -iUDP:53 -iTCP:80 -iTCP:443 -iTCP:5380 -sTCP:LISTEN                    # plus rien du homelab
```
