# 6. Agent ngrok

L'agent ngrok ouvre un tunnel sortant depuis la machine du homelab et publie une URL HTTPS sur
Internet. Il n'y a ni port à ouvrir sur la box ni IP publique à obtenir.
Retour à l'[index](../README.md).

## Créer le compte et récupérer le token

1. Créez un compte gratuit sur <https://dashboard.ngrok.com/signup>.
2. Copiez votre authtoken depuis <https://dashboard.ngrok.com/get-started/your-authtoken>.
3. Notez votre **domaine de développement** (fixe, de la forme `xxx.ngrok-free.dev`) dans
   <https://dashboard.ngrok.com/domains>. L'URL publique reste ainsi la même d'une session à l'autre :
   vous pouvez l'imprimer en QR code.

## Installer

```bash
brew install ngrok                                   # macOS
```
**Linux (Debian, Ubuntu)**
```bash
curl -sSL https://ngrok-agent.s3.amazonaws.com/ngrok.asc | sudo tee /etc/apt/trusted.gpg.d/ngrok.asc >/dev/null \
  && echo "deb https://ngrok-agent.s3.amazonaws.com bookworm main" | sudo tee /etc/apt/sources.list.d/ngrok.list \
  && sudo apt update && sudo apt install ngrok
```
**Windows** : `winget install ngrok -s msstore` (ou `scoop install ngrok`).

## Configurer le token, hors du dépôt

```bash
read -rs NGROK_AUTHTOKEN                             # coller le token, puis Entrée
ngrok config add-authtoken "$NGROK_AUTHTOKEN" && unset NGROK_AUTHTOKEN
ngrok config check
```
Attendu : `Valid configuration file at …`. Le token est stocké dans la configuration de l'agent :
- macOS : `~/Library/Application Support/ngrok/ngrok.yml`
- Linux : `~/.config/ngrok/ngrok.yml`
- Windows : `%LocalAppData%\ngrok\ngrok.yml`

Ne copiez jamais ce fichier dans un dépôt. Si le token fuit, révoquez-le depuis le tableau de bord.

## Vérifier

Ce test publie réellement un service sur Internet. Faites-le uniquement avec l'application de la démo,
port-forward lancé ([README principal](../../README.md), étape 4), puis arrêtez-le avec **Ctrl+C**.
Depuis ce dossier :
```bash
ngrok http 127.0.0.1:8000 --traffic-policy-file ../../ngrok/traffic-policy.yml --url https://<votre-domaine>.ngrok-free.dev
```
Attendu : `Forwarding https://<votre-domaine>.ngrok-free.dev -> http://127.0.0.1:8000`. Ouvrez l'URL
depuis un téléphone **en données mobiles** : la page « Hello world » s'affiche.

La [Traffic Policy](../../ngrok/traffic-policy.yml) réécrit l'en-tête `Host` en `hello.lab.local`.
Sans cette réécriture, la Gateway, qui n'accepte que `*.lab.local`, répondrait 404.

## Page d'avertissement du plan gratuit

Sur le plan gratuit, ngrok affiche une page d'avertissement aux navigateurs avant le site. Touchez
**Visit Site** : un cookie la masque ensuite pendant 7 jours pour ce domaine, dans ce navigateur.
`curl` et les clients qui ne sont pas des navigateurs ne la voient pas.

## Dépannage

- **`ERR_NGROK_4018` ou demande d'authentification** : le token n'est pas configuré.
  Relancez `ngrok config add-authtoken`.
- **`502 Bad Gateway` sur l'URL publique** : rien n'écoute sur `127.0.0.1:8000`. Lancez le
  port-forward de la démo.
- **`404` sur l'URL publique** : la Traffic Policy n'est pas chargée. Vérifiez l'option
  `--traffic-policy-file`.

Fin de la préparation. Faites la [vérification finale](../README.md#vérification-finale), puis testez
votre homelab avec le [README principal](../../README.md). Pour tout retirer plus tard :
[7. Désinstaller](../07-desinstallation/README.md).
