# L'alarme

L'onglet **Automatisations** a une section **Alarme** : une alarme pour la maison, qu'on arme en partant et
qui surveille les capteurs choisis.

> **Pour l'instant c'est un essai silencieux.** L'alarme passe par tous ses états, demande le code, tient son
> historique et peut [prévenir vos téléphones](#prévenir-les-téléphones), mais ne fait aucun bruit. C'est le moment
> de voir ce qui l'aurait déclenchée (un chat, une caméra trop sensible) avant d'y brancher une sirène.

Ce n'est pas une alarme certifiée : elle dépend de Home Assistant et du réseau, et n'a pas de batterie de secours.

## Les réglages

Bouton **Réglages** de la section. Ils ne se changent que quand l'alarme est désarmée.

| Réglage | Ce qu'il fait |
|---|---|
| **Capteurs qui la déclenchent** | Parmi ceux que `paddock.yaml` nomme, les mêmes que pour les automatisations : `automations.sensors`, les détecteurs de présence des lumières, les capteurs « personne » des caméras (voir [automations.md](automations.md#les-capteurs)). |
| **Délai de sortie** | Le temps de quitter la maison après « Armer » : pendant ce délai, rien ne la déclenche. De *Aucun* à 10 minutes. |
| **Délai d'entrée** | Le temps de taper le code après une détection, avant que l'alarme se déclenche. De *Aucun* à 1 minute. |
| **Durée de l'alarme** | Une fois déclenchée, elle le reste ce temps-là, puis se réarme toute seule. |
| **Armement** | *Toute seule quand tout le monde a quitté la zone* : elle s'arme quand la dernière personne de `people` sort de la zone choisie. Voir [La zone](#la-zone). |
| **Désarmement** | Seulement avec l'armement automatique : *Toute seule quand la première personne entre dans la zone*. Désactivé par défaut. Voir [Se désarmer toute seule](#se-désarmer-toute-seule). |
| **Code de désarmement** | 4 à 8 chiffres. Sans code, un appui suffit pour désarmer. |

## Resté ouvert

L'alarme réagit à un **changement** : une porte ou une fenêtre déjà ouverte à l'armement ne la déclenche pas, et n'est
pas signalée tant qu'elle reste ouverte. Pour que ce ne soit pas une surprise :

- **Un appui sur Armer** nomme d'abord ce qui est ouvert, avec **Armer quand même** ou Annuler.
- **L'armement automatique** n'est pas bloqué ; la notification nomme ce qui est resté ouvert.

Cela concerne les capteurs **choisis pour l'alarme** dont la classe d'appareil est une porte, une fenêtre, une porte de
garage ou une ouverture. La notification demande la version 0.18.0 de l'intégration.

## Prévenir les téléphones

Dans les réglages, **Prévenir ces téléphones** liste les **iPhone de l'app Paddock** (dès qu'elle est connectée à la
maison et que les notifications sont autorisées) et les téléphones où l'**application Home Assistant** est installée
(ses services `notify.mobile_app_…`). Ceux qu'on coche reçoivent une notification :

- à une **détection** (le capteur, et le temps avant l'alarme) ;
- quand l'alarme se **déclenche** ;
- quand elle s'**arme toute seule**, en nommant les [portes et fenêtres restées ouvertes](#resté-ouvert), ou qu'elle n'a pas pu (quelqu'un n'est pas localisé) ;
- quand elle se **désarme toute seule** : « Alarme désarmée : Sam est rentré·e ».

Les deux premières sont urgentes : sur iPhone, elles passent même en mode Concentration. Une nouvelle alerte
remplace la précédente, et désarmer la retire des téléphones. Pendant l'essai silencieux, le titre commence par
« Essai ». **Envoyer un essai** vérifie qu'un téléphone les reçoit, avant d'enregistrer. Les messages sont dans la
langue de `paddock.yaml` (`locale`).

Seuls ces téléphones peuvent être choisis : l'alarme ne peut pas appeler un autre service. Il faut la version 0.12.0
de l'intégration, et la 0.13.0 pour les iPhone de l'app Paddock.

Les iPhone de l'app Paddock sont prévenus par le relais Paddock (`push.pad.how`, le code est dans
[`server/push-relay`](../../server/push-relay)), qui seul détient la clé d'Apple. Chaque iPhone crée sa propre clé
et ne la donne qu'à son Home Assistant : chaque notification est chiffrée pour lui avant de partir, et ni le relais
ni Apple ne peuvent la lire. Ils ne voient que le titre « Paddock ». Une alerte retirée au désarmement n'est pas
reprise sur ces iPhone : la suivante la remplace.

## Les autres notifications de la maison

À côté de **Réglages**, le bouton **Notifications** (une cloche sur l'iPhone) règle ce que Home Assistant dit aux
mêmes téléphones en dehors de l'alarme, même quand les apps sont fermées. Seul ce que `paddock.yaml` nomme est
proposé :

| Notification | Quand | Ce qui la permet |
|---|---|---|
| **On sonne** | à chaque coup de sonnette, avec l'image de la caméra | `cameras.doorbell` |
| **Une caméra voit quelqu'un** | au plus une fois toutes les 10 minutes par caméra | le capteur `person` d'une caméra, ou `home.alerts.people` |
| **Portail resté ouvert** | une fois, quand il est ouvert depuis `alertAfterMinutes` | `home.gate` |
| **Pile faible** | une fois, quand elle passe sous `batteryLow` | `home.alerts.batteries` |

Sans téléphone choisi, rien n'est envoyé. Un coup de sonnette répété dans les 30 secondes ne prévient qu'une fois.
Si la maison s'emballe (une automatisation qui boucle, un capteur qui clignote), chaque téléphone reçoit au plus
30 notifications par heure ; celles de l'alarme passent toujours. Il faut la version 0.13.0 de l'intégration.

## La zone

Avec l'armement automatique, on choisit une **zone de Home Assistant**, celle dessinée sur sa carte
(**Paramètres → Zones** ; *Maison* existe toujours). Tant qu'une personne de `people` est dans la zone, l'alarme
ne s'arme pas toute seule ; quand la dernière en sort, elle s'arme. Une zone plus large que la maison (le quartier,
300 à 500 m) évite qu'elle s'arme quand on est au jardin ou chez le voisin.

Comment Paddock sait qui est dans la zone :

- **Un téléphone qui donne sa position** (l'application Home Assistant) : sa distance au centre de la zone. La
  précision du GPS compte en faveur de « dans la zone » : mieux vaut armer un peu tard qu'avec quelqu'un à la maison.
- **Un suivi sans position** (box, Wi-Fi) : la zone que Home Assistant indique. *Maison* compte comme dans une zone
  plus large qui l'entoure ; *absent* compte comme dehors.
- **Personne sans suivi** (« inconnu » dans Home Assistant) : Paddock ne sait pas où elle est. Par défaut l'alarme
  ne s'arme alors **pas** toute seule, parce que cette personne est peut-être à la maison, et l'historique le note
  (« Pas armée : personne non localisée »). L'option **Ignorer les personnes non localisées** ne compte que celles
  qu'on peut localiser.

Les réglages montrent en direct qui est dans la zone, dehors ou non localisé, et ce qui se passerait au prochain départ.

## Se désarmer toute seule

Désactivé par défaut, et proposé seulement quand *Toute seule quand tout le monde a quitté la zone* est activé et que
`paddock.yaml` a des `people` : il s'appuie sur la même surveillance des personnes. Quand la **première** personne de
`people` entre dans la zone choisie, une alarme **qui s'est armée toute seule** se désarme, qu'elle soit en
décompte, armée ou dans son délai d'entrée. L'historique note « Désarmée : quelqu'un est rentré » avec le nom de la
personne, et les téléphones choisis sont prévenus (« Alarme désarmée : Sam est rentré·e »).

Ce qu'il **ne fait pas** :

- Une alarme armée à la main, au clavier ou depuis un écran, n'est pas désarmée : elle demande toujours le code.
- Une alarme **déclenchée** n'est pas désarmée : elle demande toujours le code.
- Une position incertaine ne compte pas. Pour armer, une position GPS douteuse compte comme *dedans* (mieux vaut
  armer un peu tard). Pour **désarmer**, c'est l'inverse : une position ne compte comme dedans que si tout son cercle
  de précision GPS tient dans la zone (`distance + précision ≤ rayon`), si bien qu'une seule position imprécise, loin de
  la maison, ne désarme jamais la maison. Un suivi sans position (box, Wi-Fi) compte quand Home Assistant dit que la
  personne est dans la zone.

> **Choisissez une petite zone pour cela.** Une zone large, conseillée pour l'armement (le quartier, 300 à 500 m),
> désarmerait l'alarme **depuis la rue**, avant que personne soit à la porte. Avec cette option, prenez une zone qui
> est la maison et son jardin.

Il faut la version 0.15.0 de l'intégration (redémarrez Home Assistant après la mise à jour).

## Au quotidien

1. **Armer** : le compte à rebours du délai de sortie s'affiche (« Active dans 0:42 »), puis « Armée ».
2. **Un capteur détecte quelque chose** : tous les écrans sortent de la veille et affichent qui a détecté, le
   temps restant et le clavier. Le bon code désarme.
3. **Personne ne tape le code** : l'alarme est « Déclenchée » pour la durée réglée, puis se réarme.

On désarme aussi à tout moment depuis la section (« Désarmer », ou « Annuler » pendant le délai de sortie).
Après cinq codes faux de suite, le clavier refuse tout pendant une minute.

L'**historique**, dans les réglages, garde les quarante dernières lignes : armée, détection et par quel capteur,
déclenchée, désarmée, code incorrect.

## Bon à savoir

- L'alarme est gardée et exécutée par l'intégration Paddock, dans Home Assistant : elle fonctionne tablette
  éteinte, reste armée après un redémarrage de Home Assistant, et tous les écrans montrent le même état.
- Seule l'empreinte du code est gardée, jamais le code ; aucun écran ne peut le lire.
- Un capteur qui ne répond plus puis revient n'a rien détecté. Un capteur déjà en train de détecter au moment
  où l'alarme s'arme ne la déclenche pas : il faut une nouvelle détection.
- À chaque changement d'état, l'intégration émet l'événement `paddock_alarm` (`state`, `before`, `sensor`,
  `silent`). Une automatisation de Home Assistant peut s'en servir, par exemple pour envoyer une notification.
- Elle suit le réglage `automations.enabled` : sans les automatisations, pas d'alarme.
- Il faut la version 0.9.0 ou plus de l'intégration, la 0.11.0 pour la zone (redémarrez Home Assistant après la mise à jour).
