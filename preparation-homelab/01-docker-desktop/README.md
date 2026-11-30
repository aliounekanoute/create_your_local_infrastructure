# 1. Docker Desktop

Docker Desktop fournit le moteur Docker (dans une petite VM Linux) et, à l'étape 2, le cluster
Kubernetes. Retour à l'[index](../README.md).

## Installer

**macOS** (au moins 4 Go de RAM ; versions macOS courantes et deux précédentes)
```bash
brew install --cask docker-desktop
open -a Docker            # accepter la licence au premier lancement
```
Sans Homebrew, téléchargez `Docker.dmg` depuis <https://docs.docker.com/desktop/setup/install/mac-install/>
puis :
```bash
sudo hdiutil attach Docker.dmg
sudo /Volumes/Docker/Docker.app/Contents/MacOS/install --accept-license
sudo hdiutil detach /Volumes/Docker
```

**Windows** : backend WSL 2 (WSL ≥ 2.1.5, Windows 10 22H2 ou Windows 11 23H2 minimum,
virtualisation activée dans le BIOS/UEFI). Téléchargez l'installeur, puis dans PowerShell :
```powershell
Start-Process 'Docker Desktop Installer.exe' -Wait install
```

**Linux (Ubuntu)** : KVM requis (le module `kvm` doit être chargé et l'utilisateur doit appartenir au
groupe `kvm`). Téléchargez `docker-desktop-amd64.deb` depuis
<https://docs.docker.com/desktop/setup/install/linux/ubuntu/>, puis :
```bash
sudo apt-get update
sudo apt install ./docker-desktop-amd64.deb
```

## Configurer

1. **Settings → Resources** : allouez **au moins 8 Go de mémoire** et 4 CPU. Kubernetes et Nexus
   en ont besoin.
2. **Connectez-vous à Docker Hub** (compte gratuit). Les pulls anonymes sont limités par adresse
   IP, et la limite est vite atteinte sur un réseau partagé :
   ```bash
   docker login
   ```
   En dépannage, une image officielle peut être tirée depuis le miroir de Google, puis retaguée :
   ```bash
   docker pull mirror.gcr.io/library/python:3.13.18-slim-trixie
   docker tag  mirror.gcr.io/library/python:3.13.18-slim-trixie python:3.13.18-slim-trixie
   ```

## Vérifier

```bash
docker version --format 'client {{.Client.Version}} / serveur {{.Server.Version}}'
docker run --rm hello-world | grep -m1 'Hello from Docker!'
docker info | grep -i 'HTTPS Proxy'
```
Attendu : les deux versions s'affichent, puis `Hello from Docker!`.

Sur macOS, la dernière commande affiche `HTTPS Proxy: http.docker.internal:3128`. Docker Desktop
fait sortir le trafic des registres par la machine hôte. C'est ce qui permettra plus tard au moteur
de joindre `docker-group.lab.local` grâce au DNS de l'hôte.

## Dépannage

- **`Cannot connect to the Docker daemon`** : Docker Desktop n'est pas démarré
  (`open -a Docker`), ou il est encore en cours de démarrage.
- **`toomanyrequests`** : la limite de pulls de Docker Hub est atteinte. Lancez `docker login`
  ou passez par le miroir ci-dessus.

Étape suivante : [2. Kubernetes](../02-kubernetes/README.md).
