# Comptes, sécurité et accès depuis l'extérieur

## Ce qui est où

- **L'application** (`/local/paddock/…`) est lisible par n'importe qui sur votre réseau, sans connexion, comme tout
  ce qui est dans le dossier `www` de Home Assistant. C'est pour cela qu'elle ne contient rien sur votre maison.
- **`paddock.yaml`** n'est envoyé que par la connexion authentifiée de Home Assistant, par l'intégration Paddock.
  Tout utilisateur connecté peut le lire en entier, administrateur ou non, y compris les clés référencées par
  `!secret` (la clé RAWG). N'y mettez rien qu'un membre du foyer ne devrait pas voir.
- **Les automatisations** (horaires et modes) peuvent être créées et modifiées par tout écran connecté, administrateur ou non.
  Elles ne peuvent agir que sur les appareils listés dans `paddock.yaml`, et peuvent fermer le portail mais jamais l'ouvrir.
- **L'alarme** peut être armée par tout écran connecté. La désarmer demande son code quand il y en a un ; seule
  l'empreinte du code est gardée dans Home Assistant, et ses réglages ne se changent que désarmée (voir [alarm.md](alarm.md)).
- **Les notifications vers les iPhone de l'app Paddock** passent par le relais Paddock, chiffrées pour chaque
  téléphone avec une clé que seuls le téléphone et votre Home Assistant ont : le relais et Apple voient le titre
  « Paddock » et rien d'autre (voir [notifications.md](notifications.md#ce-que-voit-le-relais)). Tout écran
  connecté peut choisir les téléphones prévenus.
- **Le mot de passe** saisi dans l'écran de connexion de Paddock n'est envoyé qu'à votre Home Assistant et n'est
  jamais enregistré. Home Assistant crée en échange un jeton au nom de l'appareil (« Paddock · tablet · date »),
  de longue durée (10 ans), listé dans le profil du compte : **Sécurité → Jetons d'accès longue durée**.
- **Ce jeton**, ou celui que vous collez vous-même, n'est stocké que sur cet appareil (stockage du navigateur).
  Quelqu'un qui tient l'appareil déverrouillé a les droits de ce compte.
- **L'écran de connexion de Paddock** n'existe que là où Home Assistant lui répond : une page servie par
  Home Assistant lui-même (`/local/paddock.html`) et l'application de bureau. Partout ailleurs, et pour un compte
  qui se connecte autrement que par nom et mot de passe, Paddock passe la main à la page de connexion de Home Assistant.

## Un compte par écran, sans droits d'administrateur

Une tablette murale est dans un couloir : donnez-lui un compte qui ne peut pas modifier Home Assistant.

1. Home Assistant → **Paramètres → Personnes → Utilisateurs → Ajouter un utilisateur**. Nommez-le d'après
   l'écran (par exemple *Tablette*), laissez **Administrateur** décoché.
2. Sur la tablette, connectez Paddock avec le nom et le mot de passe de cet utilisateur.

### Passer la tablette sur son propre compte, à distance

Si la tablette est déjà connectée avec un compte administrateur, inutile d'y toucher.
De n'importe où, en tant qu'administrateur, appelez :

```yaml
action: paddock.assign_account
data:
  user: Tablette
```

La tablette le remarque, demande à Home Assistant un jeton pour cet utilisateur, l'enregistre et se recharge. Les règles :

- seul un administrateur peut appeler le service, et l'utilisateur visé ne doit pas être administrateur ;
- seul un appareil actuellement connecté en administrateur peut réclamer le jeton, une seule fois, dans les 10 minutes ;
- le jeton est de longue durée (10 ans) et apparaît dans le profil de cet utilisateur, où vous pouvez le révoquer.

Supprimez ensuite le jeton d'administrateur que la tablette utilisait (votre profil → Sécurité).
L'application de bureau ignore ce service : un ordinateur garde le compte avec lequel vous l'avez connecté.

## Accès depuis l'extérieur

**Ne redirigez pas un port de votre box vers Home Assistant** pour utiliser Paddock hors de chez vous : cela
l'expose à tout Internet.

Utilisez plutôt un réseau privé. Avec [Tailscale](https://tailscale.com) (gratuit pour un usage personnel) :

1. Installez l'application **Tailscale** dans Home Assistant et connectez-vous.
2. Dans sa configuration, annoncez votre réseau local comme route de sous-réseau (par exemple `192.168.1.0/24`).
3. Dans la console d'administration Tailscale, approuvez cette route pour la machine Home Assistant et désactivez l'expiration de sa clé.
4. Installez Tailscale sur votre téléphone ou votre ordinateur et connectez-vous avec le même compte.

Vos appareils joignent alors Home Assistant à son adresse habituelle, de partout, sans rien ouvrir sur Internet.
Home Assistant Cloud (Nabu Casa) fonctionne aussi : saisissez son adresse dans l'écran de connexion de Paddock.

## Deux maisons

Un écran qui passe d'une maison à l'autre ([install.md](install.md#ajouter-une-maison-secondaire)) garde un jeton des
**deux** : chaque Paddock garde le sien, et le point en garde un de plus pour l'autre maison. Donc :

- utilisez dans chaque maison un compte qui n'est **pas** administrateur ;
- préférez `https` pour les deux, surtout d'une maison à l'autre ;
- si l'écran est perdu, supprimez ses jetons dans les deux maisons.

La seconde connexion ne fait que lire : elle n'agit que si vous touchez un bouton sous la caméra de la sonnette de
l'autre maison. Paddock n'accepte un retour de connexion de Home Assistant que si cet écran l'a demandé.

**Se connecter à …** fait créer par l'autre maison un jeton pour cet écran. Elle ne le donne qu'après un toucher sur
**Autoriser**, seulement à l'adresse que son propre `paddock.yaml` déclare, et après le `#` de l'adresse, qui n'est pas
envoyé à un serveur. Ce jeton a les droits du compte connecté là-bas.

## Si un appareil est perdu

Home Assistant → profil du compte utilisé par cet appareil → **Sécurité** → **Jetons d'accès longue durée** →
supprimez celui qui porte son nom (« Paddock · phone · … », avec la date de la connexion).
L'appareil redemande alors de se connecter ; les autres écrans ne sont pas touchés.
S'il était sur Tailscale, retirez-le aussi dans la console d'administration Tailscale.
