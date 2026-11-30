# 2. Cluster Kubernetes dans Docker Desktop

Docker Desktop crée un cluster Kubernetes local, sans autre installation. Prérequis :
[1. Docker Desktop](../01-docker-desktop/README.md).

## Créer le cluster

Dans Docker Desktop : **Kubernetes → Create cluster**, choisissez le type, puis **Create**.

| Type | Nœuds | Version | Images construites avec `docker build` |
|------|-------|---------|-------------------------------------|
| **kubeadm** (recommandé pour la démo) | 1 | fixée par Docker Desktop | visibles directement par le cluster (testé) |
| kind | plusieurs | au choix | non testé : passez par le registre Nexus (étape 5) |

Comptez environ une minute.

## Installer kubectl et Helm

Docker Desktop installe `kubectl` (`/usr/local/bin/kubectl` sur macOS). Helm servira à l'étape 4 :
```bash
brew install helm                                     # macOS
# Linux : curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
# Windows : winget install Helm.Helm
```

## Vérifier

```bash
kubectl config use-context docker-desktop
kubectl get nodes -o wide
kubectl get storageclass
```
Attendu :
- un nœud `docker-desktop` en `Ready` ;
- `CONTAINER-RUNTIME` en `docker://…` (type kubeadm) ;
- une StorageClass `hostpath (default)`, que Nexus utilisera en variante Kubernetes.

Test de visibilité d'une image locale par le cluster (sans registre) :
```bash
docker pull busybox:1.36 && docker tag busybox:1.36 homelab/image-test:1
kubectl run image-test --image=homelab/image-test:1 --image-pull-policy=Never --restart=Never -- echo "image locale OK"
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/image-test --timeout=60s && kubectl logs image-test
kubectl delete pod image-test && docker image rm homelab/image-test:1
```
Attendu : `image locale OK`. Si le Pod reste en `ErrImageNeverPull`, le cluster ne voit pas les
images locales : utilisez le registre Nexus.

## Dépannage

- **Le nœud reste `NotReady`** : redémarrez Docker Desktop. En dernier recours, réinitialisez le
  cluster depuis **Kubernetes → Reset cluster** (efface tous les objets du cluster).
- **Mauvais contexte** : `kubectl config get-contexts`, puis `kubectl config use-context docker-desktop`.

Étape suivante : [3. Technitium](../03-technitium/README.md).
