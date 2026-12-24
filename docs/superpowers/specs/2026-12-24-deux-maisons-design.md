# Deux maisons : passer de la principale à la secondaire (tablette et iPhone)

## Intention

Une personne avec une maison secondaire veut la gérer dans Paddock, sans application ni interface différente,
et basculer d'une maison à l'autre en deux touchers. Peu de monde en a besoin : c'est une **option de la
communauté**, invisible tant qu'elle n'est pas réglée, et qui ne suppose rien d'une installation particulière.

## Objectifs

- Tablette (et navigateur, y compris sa disposition téléphone) et app iPhone.
- Toujours savoir dans quelle maison on agit.
- Voir qu'il se passe quelque chose dans l'autre maison, et recevoir ses notifications comme aujourd'hui.
- Un réglage court dans `paddock.yaml`, documenté en anglais et en français.

## Hors périmètre

- Apps Mac, Apple TV et bureau (Tauri) : plus tard. Le bouton n'y apparaît pas.
- Plus de deux maisons.
- Une vue qui mélange les deux maisons, ou des automatisations entre elles.
- Widgets et actions rapides de la seconde maison sur l'iPhone.

## À éviter

- Que quelqu'un sans seconde maison voie le moindre changement.
- Agir sur la mauvaise maison sans le savoir.
- Une tablette murale bloquée sur une page d'erreur parce que l'autre maison ne répond pas.

## Ce qu'il faut chez soi

- Un Home Assistant par maison, chacun avec Paddock et son propre `paddock.yaml`.
- La seconde joignable à distance, au choix : Nabu Casa, VPN ou reverse proxy.
- Un compte Home Assistant sur chacune (non administrateur conseillé).

## Approches envisagées

| Approche | Pour | Contre |
|---|---|---|
| **A. Chaque maison garde son Paddock ; la tablette ouvre l'autre adresse** | petit, aucune donnée mélangée | la page se recharge |
| B. L'application garde deux connexions | seule possibilité pour une app native | plus de travail |
| C. Remonter la seconde maison dans le premier Home Assistant | presque aucun code | tout tombe avec le lien ; alarme et météo pensées pour un foyer |

Retenu : **A pour la tablette et le navigateur, B pour l'iPhone**. C est écartée.

## Réglage

```yaml
multiHome:
  name: Home                      # le nom de cette maison
  others:                         # une seule entrée pour l'instant
    - name: Cabin
      url: https://cabin.example.org
```

- Bloc facultatif. Absent : rien ne change.
- Une liste, limitée à un élément, pour pouvoir lever la limite sans changer le fichier des gens.
  Un élément de trop : avertissement, ignoré.
- `name` obligatoire et court (conseil : 12 caractères ; au-delà il est coupé avec « … »).
- `url` : adresse `http://` ou `https://` du Home Assistant, sans chemin. Tout autre schéma est refusé
  (`validateConfig`). Ni jeton ni mot de passe.
- Pour revenir depuis la tablette, l'autre maison déclare la première de la même façon.

## Tablette et navigateur

![Tablette](images/deux-maisons-tablette.png)

- `⌂ Home ›` au-dessus de l'heure, centré à la hauteur de la barre des onglets. Les intervalles du bandeau se
  resserrent pour lui faire place, seulement quand le bloc est réglé.
- Au toucher, deux boutons (`Segmented`) se déploient vers la droite. Ils se referment après 5 s, au toucher
  ailleurs ou avec Échap.
- Choisir l'autre maison : Paddock vérifie d'abord qu'elle répond. Sinon, message « maison injoignable » et on
  reste. Si la vérification est impossible (page en https vers une adresse http), on y va directement.
- On ouvre `<url>/local/paddock.html`. La première fois, l'écran de connexion habituel s'affiche.
- Disposition téléphone du navigateur : le grand titre de l'accueil porte le nom, comme sur l'iPhone ci-dessous.

**Retour automatique (proposition, à confirmer).** Une tablette ouverte sur l'autre maison par ce bouton revient
toute seule après 5 minutes sans toucher, pour qu'on n'éteigne pas le chauffage du chalet en croyant agir chez
soi. La visite est marquée dans l'adresse ; une tablette installée au chalet n'est pas concernée.

## iPhone

![iPhone](images/deux-maisons-iphone.png)

- Sur l'accueil, le grand titre devient le nom de la maison suivi de `›` ; au toucher, les deux boutons prennent
  sa place. Sur les autres onglets, le nom passe sur la petite ligne, à côté du point de connexion.
- La **maison principale** est celle déjà connectée dans l'app. Son `paddock.yaml` définit la paire ; le bloc de
  la seconde est ignoré sur l'iPhone.
- La première bascule ouvre la connexion à la seconde (identifiant et mot de passe, jeton longue durée dans le
  trousseau, adresse préremplie). Les Réglages permettent de l'oublier.
- Les clés actuelles (`ha.token`, `ha.local`, `ha.external`, `paddock.config`) restent celles de la principale ;
  la seconde a les siennes. Une mise à jour ne déconnecte personne.
- La bascule arrête la connexion, vide l'état (entités, automatisations, alarme, images) et recharge.
  Si la seconde ne répond pas, un bouton permet de revenir.
- Masqué en mode démonstration.

**Limite de cette version :** widgets et actions rapides restent ceux de la maison principale.

## Le point sur l'autre maison

En pastille au coin du nom (`⌂ Home● ›`) et, ouvert, sur le bouton de la maison concernée.

| Point | Sens | Priorité |
|---|---|---|
| rouge | son alarme sonne | 1 |
| gris | elle ne répond plus, ou on ne s'y est pas encore connecté sur cet appareil | 2 |
| jaune | une ouverture sans personne, un portail resté ouvert, une personne détectée, ou un passage pas encore vu (sonnette, personne) | 3 |
| aucun | joignable et rien à signaler | |

- L'absence de point ne veut jamais dire « pas vérifié ».
- L'appareil garde une seconde connexion à l'autre maison. Elle ne fait que lire, sauf pour les commandes de la
  vue d'une sonnette (voir plus bas) : sa configuration, puis les règles
  d'alerte déjà dans `core/src/domain`, appliquées à ses entités.
- Visible seulement quand Paddock est à l'écran. Sur iPhone, les notifications couvrent le reste.
- Tablette : le jeton de l'autre maison s'obtient par la page de connexion de Home Assistant là-bas
  (`signInElsewhere`), rangé à part des identifiants de la maison de la page. Avant cela, le retour de connexion
  doit n'accepter que ce que cet appareil a demandé (valeur aléatoire et adresse attendue gardées en
  `sessionStorage`), pour qu'un lien piégé ne remplace aucun compte.

- Un passage laisse son point jusqu'à ce qu'on aille voir cette maison. Il ne compte que ce qui arrive pendant
  que Paddock est ouvert et connecté.

## Sonnette de l'autre maison

Comme aujourd'hui chez soi : **on sonne, la caméra s'affiche en plein écran** (tablette, et app iPhone ouverte),
et se ferme toute seule au bout du même délai.

- Le nom de la maison est écrit en grand sur la vue, pour qu'on ne croie pas qu'on sonne ici.
- Les commandes présentes sur la vue agissent sur la maison qui sonne.
- Si les deux sonnent en même temps, celle de la maison affichée passe devant.
- Les autres événements (personne vue, alerte, alarme) : le point, et la notification sur l'iPhone. Rien ne
  prend l'écran. La tablette n'a pas de notifications, comme aujourd'hui.
- À vérifier tôt : la vidéo en direct depuis une autre adresse. Si elle demande un réglage de plus sur l'autre
  Home Assistant, on affiche l'image de la caméra rafraîchie.

## Notifications sur l'iPhone

Chaque Home Assistant envoie les siennes, réglées chez lui comme aujourd'hui, quelle que soit la maison affichée.

- L'app s'inscrit auprès des deux (`paddock/push/register`) avec **une clé de chiffrement par maison**
  (`push.secret` pour la principale, une seconde pour l'autre).
- L'extension de notification essaie les deux clés : celle qui ouvre le message désigne la maison. Elle prend
  alors son adresse et son jeton pour la photo, et ajoute le nom de la maison au titre.
- Toucher la notification bascule sur cette maison, puis ouvre la caméra.
- Oublier la seconde maison efface sa clé : ce qu'elle enverrait encore ne s'ouvre plus. Retirer aussi
  l'iPhone de ses réglages de notifications.
- L'intégration et le relais ne changent pas.

## Où cela touche le code

| Partie | Changement |
|---|---|
| `packages/core/src/config/schema.ts`, `validate.ts` | le bloc `multiHome` |
| `packages/core/src/domain/` | fonctions pures testées : faut-il afficher, adresse à ouvrir, retour d'une visite |
| `packages/ui` | composant du nom qui se déploie, sans rien savoir de Home Assistant |
| `apps/tablet` | `Sidebar`, `PhoneShell`, textes dans toutes les langues |
| `paddock.config.example.ts`, `paddock.example.yaml` | exemple fictif |
| `apps/apple/Shared/PaddockConfig.swift` | le même bloc, et son test |
| `apps/apple/Homation` | en-tête, seconde connexion, point, inscription aux notifications, Réglages |
| `apps/apple/Shared/PushPhone.swift`, `NotificationService` | une clé par maison, photo et titre de la bonne |
| `core/src/ha/signin.ts`, `apps/tablet/src/main.tsx` | retour de connexion vérifié |

L'intégration Python ne change pas : elle sert déjà le fichier tel quel.

## Documentation

- `docs/en` et `docs/fr`, `configuration.md` : le réglage.
- `install.md` (deux langues) : « Ajouter une maison secondaire », pas à pas (installer Paddock là-bas, accès à
  distance, déclarer chaque maison dans l'autre, se connecter une fois), et le mode kiosque qui doit autoriser
  la seconde adresse.
- `security.md` : un compte non administrateur sur chaque maison, préférer https.
- `notifications.md` : les notifications des deux maisons ; les widgets restent sur la principale.

## Vérification

Tests Vitest (validation, domaine), test Swift du modèle, les commandes habituelles avant de finir, contrôle à
393 px, essai sur la tablette et un iPhone réels avec deux Home Assistant. Aucun appareil réel n'est actionné
pour tester.

## Laissé à la réalisation

Animation exacte, durée de la vérification d'accès, formulation des messages.
