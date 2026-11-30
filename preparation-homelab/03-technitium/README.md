# 3. Technitium DNS Server

Technitium est un serveur DNS auto-hébergé. Il héberge la zone locale `lab.local` et résout
aussi les noms Internet pour les appareils qui l'utilisent. Il tourne en **service natif** :
pas de conteneur, pour qu'il reste disponible même quand Docker est arrêté.
Retour à l'[index](../README.md).

## Installer comme service

**macOS (Homebrew, service launchd)**
```bash
brew install technitium-dns
brew services start technitium-dns          # démarre maintenant et à chaque ouverture de session
```

**Linux (service systemd `dns.service`)**
```bash
curl -sSL https://download.technitium.com/dns/install.sh | sudo bash
systemctl status dns.service --no-pager
```
L'installeur fait plusieurs changements sur le système :
- il installe le runtime .NET dans `/opt/dotnet` et le serveur dans `/opt/technitium/dns` ;
- il **désactive `systemd-resolved`** et remplace `/etc/resolv.conf` par `nameserver 127.0.0.1`
  (une sauvegarde est conservée dans `/opt/technitium/dns/resolv.conf.bak`) ;
- il passe NetworkManager en `dns=none`.

Pour tout annuler : `curl -sSL https://download.technitium.com/dns/uninstall.sh | sudo bash`.

**Windows (service Windows)** : téléchargez `DnsServerSetup.zip` depuis <https://technitium.com/dns/>,
lancez l'installeur, puis vérifiez dans `services.msc` que le service Technitium DNS est
démarré et en démarrage automatique. Autorisez le port 53 (UDP et TCP) dans le pare-feu Windows.

## Vérifier le service

```bash
lsof -nP -iUDP:53 -iTCP:5380 | head -3          # macOS et Linux : le processus dotnet écoute
dig +short @127.0.0.1 example.com               # au moins une adresse IP
```

## Première connexion et token API

1. Ouvrez <http://localhost:5380>. Au premier lancement, la console se connecte automatiquement
   avec `admin` / `admin`. **Changez ce mot de passe tout de suite**, ce qui désactive aussi la
   connexion automatique.
2. Créez un token pour les scripts : **Administration → Sessions → Create Token**. Copiez-le dans
   le terminal, jamais dans un fichier du dépôt :
   ```bash
   read -rs TECHNITIUM_TOKEN && export TECHNITIUM_TOKEN     # coller le token, puis Entrée
   ```

## Créer la zone `lab.local` et les enregistrements

```bash
TECHNITIUM=http://127.0.0.1:5380
curl -fsS --get "$TECHNITIUM/api/zones/create" --data-urlencode "token=$TECHNITIUM_TOKEN" \
  --data-urlencode "zone=lab.local" --data-urlencode "type=Primary"; echo
for name in nexus docker-hosted docker-group; do
  curl -fsS --get "$TECHNITIUM/api/zones/records/add" --data-urlencode "token=$TECHNITIUM_TOKEN" \
    --data-urlencode "zone=lab.local" --data-urlencode "domain=$name.lab.local" \
    --data-urlencode "type=A" --data-urlencode "ttl=300" --data-urlencode "overwrite=true" \
    --data-urlencode "ipAddress=127.0.0.1"; echo
done
```
Attendu : `"status":"ok"` après chaque appel. Si la zone existe déjà, ignorez l'erreur du premier.

L'enregistrement de la démo, `hello.lab.local`, pointe vers l'**IP LAN** pour être joignable par les
autres appareils du réseau. Il change avec le réseau, et le script de la démo le crée ou le met à jour :
```bash
export MAC_LAN_IP=$(ipconfig getifaddr en0)      # Linux : hostname -I | awk '{print $1}'
../../scripts/technitium-dns.sh
```
La console permet de faire la même chose : **Zones → Add Zone** (`lab.local`, Primary), puis **Add Record**.

## Utiliser Technitium comme DNS de la machine

**macOS**
```bash
networksetup -listallnetworkservices                     # repérez votre interface (ex. Wi-Fi)
sudo networksetup -setdnsservers Wi-Fi 127.0.0.1
scutil --dns | grep -m2 nameserver                       # nameserver[0] : 127.0.0.1
```
Pour revenir au DNS du réseau : `sudo networksetup -setdnsservers Wi-Fi empty`.

**Linux** : l'installeur a déjà pointé `/etc/resolv.conf` vers `127.0.0.1`.

**Windows** (PowerShell en administrateur) :
`Set-DnsClientServerAddress -InterfaceAlias "Wi-Fi" -ServerAddresses 127.0.0.1`.

## Utiliser Technitium depuis les autres appareils du LAN

Technitium répond sur toutes ses interfaces et résout aussi les noms Internet pour les réseaux privés.
Chaque appareil doit simplement l'utiliser comme DNS, c'est-à-dire l'IP LAN de la machine
(`ipconfig getifaddr en0` sous macOS).

| Appareil | Où régler le DNS |
|----------|------------------|
| iPhone, iPad | **Réglages → Wi-Fi → ⓘ** du réseau → **Configurer le DNS → Manuel** → ajouter l'IP de la machine, retirer les autres |
| Android | **Paramètres → Wi-Fi** → réseau → **Modifier** → **Paramètres IP : Statique** → **DNS 1** = IP de la machine (le « DNS privé » n'accepte pas d'IP) |
| macOS, Windows, Linux | réglages DNS de l'interface réseau, comme pour la machine hôte ci-dessus |
| **Tout le réseau** | dans l'interface de la box ou du routeur : serveur DNS distribué par DHCP = IP de la machine |

Pour le réglage par DHCP, réservez d'abord une IP fixe à la machine dans la box. Sinon, le DNS de tout
le réseau casse dès que son IP change. Si la machine est éteinte, les appareils qui l'utilisent n'ont
plus de DNS : gardez le réglage par appareil pour des tests ponctuels.

**Pare-feu macOS** : s'il est activé (**Réglages Système → Réseau → Coupe-feu**), il bloque les
requêtes DNS venant du LAN. Autorisez le processus `dotnet` qui fait tourner Technitium :
```bash
/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate     # « enabled » : le pare-feu est actif
DOTNET=$(ps -o command= -p "$(pgrep -f DnsServerApp | head -1)" | awk '{print $1}')
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --add "$DOTNET"
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp "$DOTNET"
```
Le pare-feu Linux (`ufw`) et le pare-feu Windows doivent eux aussi autoriser le port 53, en UDP et en
TCP, depuis le LAN.

## Vérifier

```bash
dig +short @127.0.0.1 nexus.lab.local                    # 127.0.0.1
dig +short @"$MAC_LAN_IP" hello.lab.local                # l'IP LAN : Technitium répond via l'interface réseau
# Depuis un autre ordinateur du LAN : dig +short @<IP de la machine> example.com   -> une IP
dscacheutil -q host -a name nexus.lab.local              # macOS : résolution système -> 127.0.0.1
```

## Dépannage

- **Rien ne résout** : le service est arrêté. Relancez `brew services restart technitium-dns` ou
  `sudo systemctl restart dns.service`. Le DNS de la machine pointe vers lui : sans Technitium,
  plus aucun nom ne résout.
- **Port 53 déjà pris** : `sudo lsof -nP -i :53` (souvent dnsmasq, `systemd-resolved` ou le partage
  de connexion Windows).
- **`.local` ne résout pas sur un iPhone ou un Mac client** : ces appareils passent souvent par
  mDNS. Testez avec un appareil Android ou un PC, ou par IP (voir le Dépannage du [README principal](../../README.md#dépannage)).

Étape suivante : [4. Gateway API et Envoy Gateway](../04-gateway-api/README.md).
