# Préparation de l'environnement du homelab

Ce guide installe, sur un seul ordinateur, un homelab complet : conteneurs, Kubernetes, DNS local,
registre privé et accès depuis Internet. Le projet de test du [README principal](../README.md) vérifie
ensuite que chaque couche fonctionne.

```
                        ┌──────────────────────── Mac (ou PC) ───────────────────────────┐
 Navigateur LAN ──DNS──▶│ Technitium (:53)                                               │
                        │ Docker Desktop ─ Kubernetes ─ Envoy Gateway (:80/:443, *.lab.local)
 Internet ──ngrok──────▶│ agent ngrok          │                                         │
                        │                      ├─▶ hello-world (la démo)                 │
                        │                      └─▶ Nexus (registre Docker + proxy PyPI)  │
                        └────────────────────────────────────────────────────────────────┘
```

## Ordre d'installation

Suivez les dossiers **dans l'ordre**. Chaque étape suppose les précédentes terminées et se
termine par une vérification avec le résultat attendu.

| # | Étape | Dépend de |
|---|-------|-----------|
| 1 | [Docker Desktop](01-docker-desktop/README.md) | — |
| 2 | [Cluster Kubernetes dans Docker Desktop](02-kubernetes/README.md) | 1 |
| 3 | [Technitium DNS (zone `lab.local`)](03-technitium/README.md) | — |
| 4 | [Gateway API, Envoy Gateway et certificat TLS](04-gateway-api/README.md) | 2, 3 |
| 5 | [Nexus Repository : Docker, Kubernetes ou serveur Linux](05-nexus/README.md) | 4 |
| 6 | [Agent ngrok](06-ngrok/README.md) | — |
| 7 | [Désinstaller le homelab](07-desinstallation/README.md) | — |

Ensuite, testez votre homelab de bout en bout avec le [README principal](../README.md).
L'étape 7 sert seulement à tout retirer, quand vous n'en avez plus besoin.

## Prérequis

- **Système :** **macOS sur Apple Silicon, avec Homebrew** (<https://brew.sh>). C'est la seule
  configuration testée de bout en bout. Les installations Linux et Windows sont indiquées à chaque
  étape d'après les documentations officielles, mais n'ont pas été testées. Sous Windows, les scripts
  bash du dépôt se lancent depuis WSL 2.
- **Outils en ligne de commande :** `git`, `curl`, `dig`, `lsof` et `python3`. Ils sont fournis avec
  macOS. Sous Debian ou Ubuntu : `sudo apt install git curl dnsutils lsof python3`.
- **Mémoire :** 16 Go de RAM recommandés (Docker Desktop, Kubernetes et Nexus). Prévoyez
  30 Go de disque libre.
- **Droits :** un compte administrateur (`sudo`) pour le DNS et l'installation des outils.
- **Ports libres sur la machine :** 53 (DNS), 80 et 443 (Gateway), 5380 (console Technitium)
  et 8000 (projet de test).

## Conventions

| Nom | Pointe vers | Rôle |
|-----|-------------|------|
| `*.lab.local` (nexus, docker-hosted, docker-group…) | `127.0.0.1` | services joints depuis la machine elle-même |
| `hello.lab.local` | IP LAN de la machine | démo, joignable depuis les autres appareils du réseau |

- Lancez les commandes **depuis le dossier de l'étape** (par exemple `cd preparation-homelab/05-nexus`) :
  les chemins relatifs en dépendent.
- Aucun secret (token, mot de passe) n'est écrit dans ce dépôt : ils sont saisis dans le
  terminal ou lus depuis des variables d'environnement.
- `.local` est aussi utilisé par mDNS/Bonjour. Sur la machine hôte configurée ici, la résolution
  fonctionne. Sur d'autres appareils, en particulier Apple, testez avant de compter dessus.

## Vérification finale

```bash
docker info --format 'Docker {{.ServerVersion}}'                 # Docker répond
kubectl --context docker-desktop get nodes                       # 1 nœud Ready
kubectl -n default get gateway main-gateway                      # PROGRAMMED True
dig +short @127.0.0.1 nexus.lab.local                            # 127.0.0.1
curl -s -o /dev/null -w '%{http_code}\n' https://nexus.lab.local/service/rest/v1/status   # 200
docker pull docker-group.lab.local/library/busybox:1.36          # pull via Nexus en HTTPS
ngrok config check                                               # configuration valide
```

## Versions testées

| Outil | Version |
|-------|---------|
| macOS (Apple Silicon) | 27.2 |
| Docker Desktop | 4.99.0 |
| Kubernetes, provisioner kubeadm | 1.36.1 |
| Helm | 4.3.0 |
| Envoy Gateway | 1.5.9 |
| Gateway API | 1.4.0 |
| mkcert | 1.4.4 |
| Technitium DNS | 15.6 |
| Nexus Repository Community Edition | 3.95.0-07 |
| ngrok | 3.39.13 |
