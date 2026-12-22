# Paddock sur un téléphone

L'adresse de la tablette murale fonctionne aussi sur un téléphone : `http://<votre-home-assistant>:8123/local/paddock.html`.
Sur un écran étroit tenu à la verticale, Paddock affiche une mise en page faite pour une main ; il n'y a rien à configurer.

## Ce qui change

- **Des onglets en bas, puis Plus** : les écrans de `navigation.phone`, autant que vous voulez (sinon les quatre premiers
  de la maison) ; au-delà de quatre, la barre défile sur le côté, Plus restant au bout. Plus ouvre les autres, et un écran
  ouvert de là prend la place de Plus tant qu'on y reste. **Modifier**, dans Plus, choisit les onglets, pour tous les
  téléphones de la maison ([configuration.md](configuration.md)).
  Un écran que vous n'avez pas configuré n'est pas proposé, exactement comme sur la tablette.
- **Les pages défilent.** L'accueil montre, en une colonne, ce que la tablette répartit entre son panneau latéral et
  son écran d'accueil : le résumé du jour, la météo, les températures, le chauffage, le portail, les raccourcis,
  la musique et l'agenda.
- **Les fenêtres montent du bas** (météo, agenda, historique des températures, éditeur d'automatisation, fiche film,
  caméra) ; un appui au-dessus d'une fenêtre la ferme.
- **Un doigt sur le graphique du jour de la page Énergie** lit la demi-heure dessous : sa production et sa consommation. Pareil sur la tablette et dans l'application iPhone.
- **Les curseurs ne répondent qu'aux glissés latéraux**, pour que le doigt puisse faire défiler la page de partout.
  Une lumière s'allume toujours d'un appui sur sa tuile ; la réglette du chauffage demande un glissé latéral,
  ou les boutons − et +.
- **Ni écran de veille ni mode nuit** : le téléphone a les siens.

Tournez le téléphone à l'horizontale et vous retrouvez la mise en page tablette, en plus petit. Pour forcer une mise
en page, ajoutez `?layout=phone` ou `?layout=tablet` à l'adresse.

Dans l'**application iPhone**, les écrans restent à la verticale ; seul le direct d'une caméra tourne avec le téléphone :
à l'horizontale, l'image occupe tout l'écran, avec par-dessus le nom, les boutons son et fermer, et vos boutons de caméra.

## Se connecter

La première fois, Paddock demande le nom d'utilisateur et le mot de passe d'un compte Home Assistant, puis le code
de double authentification si le compte en a une. Le navigateur du téléphone peut les remplir s'il les a déjà
enregistrés pour Home Assistant. Le mot de passe n'est pas gardé : un jeton au nom du téléphone
(« Paddock · phone · … ») est créé dans le profil du compte, et lui seul reste sur le téléphone.
Utilisez un compte non administrateur ([security.md](security.md)).

Quand le compte se connecte d'une façon que cet écran ne connaît pas, ou quand Paddock n'est pas servi par
Home Assistant lui-même, le bouton devient « Continuer sur Home Assistant » : vous vous connectez sur sa page, qui
vous ramène à Paddock. Coller un jeton longue durée reste possible (« Utiliser un jeton d'accès »).

## Sur l'écran d'accueil, comme une application

- **iPhone (Safari)** : Partager → Sur l'écran d'accueil.
- **Android (Chrome)** : menu → Ajouter à l'écran d'accueil, ou Installer l'application.

Ouvert depuis son icône, Paddock prend tout l'écran, sans les barres du navigateur.

## Hors de la maison

Paddock est servi par votre Home Assistant : il est joignable partout où Home Assistant l'est. N'ouvrez pas
Home Assistant à tout internet pour cela ; [security.md](security.md) décrit un réseau privé (Tailscale) grâce auquel
la même adresse fonctionne à la maison et à l'extérieur. Donnez à Paddock l'adresse qui marche aux deux endroits
quand il la demande.

## Ce que ce n'est pas

Une page web, pas une application native : pas de notifications, pas de widgets, pas de CarPlay. La sonnette ne
sonne pas sur le téléphone quand Paddock est fermé. Pour les notifications, utilisez l'app iPhone Paddock ou l'app
Home Assistant : voir [notifications.md](notifications.md).
