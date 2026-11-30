# 4. Gateway API, Envoy Gateway et certificat TLS

La **Gateway API** est le standard Kubernetes pour exposer des services HTTP. **Envoy Gateway** en est
l'implémentation utilisée ici. Une seule Gateway, `main-gateway`, reçoit tout le trafic `*.lab.local`
sur les ports 80 et 443. Chaque application y rattache sa propre `HTTPRoute`.

Prérequis : [2. Kubernetes](../02-kubernetes/README.md) et [3. Technitium](../03-technitium/README.md).

## Installer Envoy Gateway

Le chart installe les CRD de la Gateway API et celles d'Envoy Gateway.
```bash
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.5.9 \
  -n envoy-gateway-system --create-namespace
kubectl wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available
```
Attendu : `deployment.apps/envoy-gateway condition met`.

La version 1.5.9 est celle qui a été testée. Une version plus récente fonctionne probablement, mais
n'a pas été vérifiée avec ce guide.

## Créer une autorité de certification locale avec mkcert

`mkcert` crée une CA locale et l'ajoute au magasin de confiance du système. Docker Desktop (macOS et
Windows) reprend ce magasin, ce qui évite toute configuration `insecure-registries`.

```bash
brew install mkcert nss                 # macOS (nss : pour Firefox)
# Linux   : sudo apt install libnss3-tools, puis le binaire depuis https://github.com/FiloSottile/mkcert/releases
# Windows : choco install mkcert   (ou : scoop bucket add extras ; scoop install mkcert)
mkcert -install
```
**Redémarrez Docker Desktop** ensuite : il ne relit les certificats de confiance qu'au démarrage.

**Docker Desktop sous Linux** : copiez la CA pour chaque registre, puis redémarrez Docker Desktop.
```bash
for r in docker-hosted.lab.local docker-group.lab.local; do
  mkdir -p ~/.docker/certs.d/$r && cp "$(mkcert -CAROOT)/rootCA.pem" ~/.docker/certs.d/$r/ca.crt
done
```

Ne partagez jamais `rootCA-key.pem` (dans le dossier affiché par `mkcert -CAROOT`).

## Créer le certificat `*.lab.local` et la Gateway

```bash
cd "$(mktemp -d)"
mkcert -cert-file lab-local.crt -key-file lab-local.key "*.lab.local" lab.local
kubectl -n default create secret tls lab-local-tls --cert=lab-local.crt --key=lab-local.key
rm lab-local.key lab-local.crt && cd -

kubectl apply -f gateway.yaml
kubectl -n default wait gateway/main-gateway --for=condition=Programmed --timeout=2m
```
Attendu : `gateway.gateway.networking.k8s.io/main-gateway condition met`.

## Vérifier

```bash
kubectl -n default get gateway main-gateway                  # ADDRESS 127.0.0.1, PROGRAMMED True
kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=main-gateway
curl -s -o /dev/null -w '%{http_code}\n' --resolve test.lab.local:80:127.0.0.1 http://test.lab.local/
curl -s -o /dev/null -w '%{http_code}\n' --cacert "$(mkcert -CAROOT)/rootCA.pem" \
  --resolve test.lab.local:443:127.0.0.1 https://test.lab.local/
```
Attendu :
- un Service `LoadBalancer` avec `EXTERNAL-IP localhost` et les ports `80` et `443` ;
- `404` aux deux `curl`. Envoy répond, mais aucune route n'existe encore pour ce nom. Le second
  `curl` passe la vérification TLS.

## À savoir pour les routes

- **Hostname :** une `HTTPRoute` doit utiliser un nom en `*.lab.local`. Sinon elle n'est rattachée à
  aucun listener et la Gateway renvoie 404.
- **Délai :** Envoy coupe une requête au bout de **15 s** par défaut. Pour un registre Docker, où les
  layers peuvent être gros, ajoutez `timeouts: {request: 600s}` à la règle. C'est déjà fait dans
  `05-nexus/gateway/httproutes.yaml`.
- **Vérifier une route :** `kubectl -n <ns> get httproute <nom> -o yaml` doit afficher, sous `status`,
  `Accepted=True` et `ResolvedRefs=True`.

## Dépannage

- **`EXTERNAL-IP` reste `<pending>`** : les ports 80 ou 443 sont déjà pris sur la machine. Trouvez le
  processus avec `sudo lsof -nP -iTCP:443 -sTCP:LISTEN`.
- **Erreur `x509: certificate signed by unknown authority` côté Docker** : relancez `mkcert -install`,
  puis redémarrez Docker Desktop.

Étape suivante : [5. Nexus](../05-nexus/README.md).
