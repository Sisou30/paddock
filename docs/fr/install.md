# Installer Paddock

Paddock se compose de trois parties :

| Partie | Où elle va | Son rôle |
|---|---|---|
| L'application | `/config/www/paddock/` dans Home Assistant | L'interface ouverte par la tablette. Elle ne contient rien sur votre maison. |
| L'intégration | `/config/custom_components/paddock/` | Donne `paddock.yaml` aux appareils connectés. |
| `paddock.yaml` | `/config/paddock.yaml`, à côté de `configuration.yaml` | Votre maison : quelles entités apparaissent où. |

Il faut un Home Assistant qui fonctionne et, sur votre ordinateur, [Node 22 ou plus récent](https://nodejs.org) et [pnpm](https://pnpm.io).

```bash
git clone https://github.com/paduction/paddock && cd paddock
pnpm install
```

## 1. Donner aux outils l'accès à Home Assistant

```bash
cp tools/deploy.example.env tools/deploy.local.env
```

Remplissez `tools/deploy.local.env` (ignoré par Git) :

- `HA_URL` et `HA_TOKEN` : utilisés par `pnpm discover` et `pnpm config:check`, qui ne font que lire.
  Créez le jeton dans Home Assistant : votre profil (en bas à gauche) → **Sécurité** → **Jetons d'accès longue durée**.
- `HA_HOST`, `HA_PORT`, `HA_KEY` : utilisés par `pnpm run deploy` pour copier les fichiers en SSH.
  Installez l'application **Terminal & SSH** dans Home Assistant et mettez votre clé publique dans sa configuration.
  Pas de SSH ? Laissez ces lignes et suivez l'installation manuelle plus bas.

## 2. Écrire paddock.yaml

Laissez Paddock regarder ce que vous avez :

```bash
pnpm discover --draft
```

Cette commande écrit :

- `paddock.yaml` : une première version faite de vos lumières, volets, personnes, agendas, caméras…
- `paddock.discovery.local.md` : toutes les entités utilisables par Paddock, classées par réglage, avec leur nom et leur pièce.

Modifiez ensuite `paddock.yaml` : retirez ce que vous ne voulez pas au mur, renommez, choisissez les icônes
(noms des [Material Symbols](https://fonts.google.com/icons), par exemple `table_lamp`).
Les écrans cinéma, films, jeux, énergie et extérieur ne sont pas devinés : copiez ces parties depuis
`paddock.example.yaml` et remplacez les identifiants d'entités, en vous aidant du fichier de découverte.

Chaque réglage est décrit dans [configuration.md](configuration.md) ; ce que chaque écran attend de
Home Assistant est dans [modules.md](modules.md).

Vérifiez votre travail aussi souvent que vous voulez :

```bash
pnpm config:check
```

La commande signale les réglages manquants ou mal écrits, et les entités qui n'existent pas dans votre Home Assistant.

Une clé ou un mot de passe ne va jamais dans `paddock.yaml` : écrivez `!secret un_nom` et mettez la valeur
dans le `secrets.yaml` de Home Assistant.

## 3. Tout copier dans Home Assistant

### Avec le script de déploiement

```bash
pnpm run deploy
```

Il construit l'application, vérifie `paddock.yaml`, puis copie l'application, l'intégration et `paddock.yaml`.

### À la main (Samba, File editor, Studio Code Server…)

```bash
pnpm build
```

Puis copiez :

- tout le contenu de `apps/tablet/dist/` sauf `loader.html` (la page, `assets/`, les icônes, `manifest.webmanifest`) → `/config/www/paddock/`
- `apps/tablet/dist/loader.html` → `/config/www/paddock.html`
- `custom_components/paddock/` → `/config/custom_components/paddock/`
- `paddock.yaml` → `/config/paddock.yaml`

L'intégration seule peut aussi s'installer avec [HACS](https://hacs.xyz) : ajoutez
`https://github.com/paduction/paddock` comme dépôt personnalisé de type *Intégration*.

## 4. Activer l'intégration

1. Redémarrez Home Assistant (une fois, puis après chaque mise à jour de l'intégration).
2. **Paramètres → Appareils et services → Ajouter une intégration → Paddock**. Il n'y a rien à remplir.

## 5. Ouvrir Paddock

Sur la tablette, ouvrez `http://<votre-home-assistant>:8123/local/paddock.html`.
Paddock demande une fois de vous connecter : le nom d'utilisateur et le mot de passe d'un compte Home Assistant
(et le code de double authentification si le compte en a une). Le mot de passe n'est pas gardé : Paddock fait créer
un jeton au nom de cet appareil, visible dans le profil du compte. Vous pouvez aussi coller un jeton longue durée
(« Utiliser un jeton d'accès »). Utilisez un compte qui n'est **pas** administrateur : voir [security.md](security.md).

Réglez ensuite la tablette comme écran mural : [tablet.md](tablet.md).

## Ajouter une maison secondaire

Une maison de vacances ou un second appartement, avec son propre Home Assistant. La tablette et le navigateur passent
alors d'une maison à l'autre et signalent ce qui se passe dans l'autre. C'est facultatif : avec une seule maison, rien
ne change. Les apps iPhone, Apple TV, Mac et bureau ne le font pas encore.

1. **Installez Paddock là-bas** comme ci-dessus, avec son propre `paddock.yaml`.
2. **Rendez chaque maison joignable depuis l'autre** avec Nabu Casa, un VPN ou un reverse proxy — jamais une
   redirection de port (voir [security.md](security.md#accès-depuis-lextérieur)). Utilisez `https` pour les deux : une
   page ouverte en `https` ne peut pas se connecter à une maison en `http`, donc ni point ni sonnette pour elle,
   seulement le changement de maison.
3. **Déclarez chaque maison dans l'autre.** Dans le `paddock.yaml` de la première :

   ```yaml
   multiHome:
     name: Maison                          # cette maison
     others:
       - name: Chalet                      # l'autre
         url: https://cabin.example.org    # son Home Assistant, sans rien après l'adresse
   ```

   et dans le `paddock.yaml` de la seconde, l'inverse. Lancez `pnpm config:check`, déployez ou copiez le fichier,
   puis rechargez la page.
4. **Changer de maison** : touchez le nom de la maison (au-dessus de l'heure ; le titre de l'accueil sur un
   téléphone), puis l'autre nom. La première fois, connectez-vous là-bas. Une tablette murale restée sur l'autre maison
   revient seule après 5 minutes sans toucher.
5. **Activer le point** : touchez le nom, puis **Se connecter à …**. Le Paddock de l'autre maison s'ouvre :
   connectez-vous, puis touchez **Autoriser**. Vous revenez avec le point actif. Une fois sur chaque écran : cette
   connexion sert aussi à vos visites.

Un navigateur kiosque limité à certaines adresses (liste blanche de Fully Kiosk) doit autoriser la seconde.

| Point à côté du nom | Ce qu'il dit de l'autre maison |
|---|---|
| aucun | Rien à signaler. |
| rouge | Son alarme sonne. |
| jaune | Quelque chose à voir : une porte ou une fenêtre ouverte sans personne, un portail resté ouvert, une personne vue, un coup de sonnette. Après une personne ou une sonnette, il reste jusqu'à ce que vous alliez voir. |
| gris | Pas de nouvelles : elle ne répond pas, ou cet écran n'y est pas connecté. |

**Sa sonnette** (`cameras.doorbell` de l'autre maison) prend l'écran comme la vôtre, sous le nom de cette maison, avec
les boutons de la caméra. Un coup de sonnette chez vous passe avant. L'image en direct utilise WebRTC ; quand cela ne
passe pas, l'image est rafraîchie toutes les deux secondes. L'écran doit être allumé sur Paddock : une tablette murale
ne reçoit pas de notification.

## Par la suite

- **Changer un réglage** : modifiez `paddock.yaml`, lancez `pnpm config:check`, puis `pnpm run deploy` (ou copiez le fichier).
  Rechargez la page sur la tablette. Home Assistant n'a pas besoin de redémarrer pour `paddock.yaml`.
- **Mettre Paddock à jour** : `git pull`, `pnpm install`, `pnpm run deploy`. Redémarrez Home Assistant si `custom_components/paddock` a changé.
- **Revoir l'écran de connexion** : ajoutez `#reglages` à l'adresse.

## En cas de problème

| Ce que vous voyez | Que faire |
|---|---|
| « Home Assistant n'a pas de réglages pour Paddock » | L'intégration n'est pas ajoutée, ou `/config/paddock.yaml` manque. |
| « paddock.yaml contient des erreurs » suivi d'une liste | Corrigez les réglages listés ; `pnpm config:check` affiche la même liste. |
| « L'accès de cet appareil a été refusé » | Son jeton a été supprimé dans Home Assistant : reconnectez-vous. |
| « Home Assistant refuse cette connexion » | Trop d'essais (Home Assistant bloque l'appareil un moment), ou un compte limité au réseau local utilisé de l'extérieur. |
| Une tuile reste vide ou grise | Son identifiant d'entité est faux ou l'appareil est hors ligne : `pnpm config:check`. |
| Un onglet manque | Cet écran n'est pas configuré dans `paddock.yaml` : voir [modules.md](modules.md). |
