# Automatisations : horaires et modes

L'onglet **Automatisations** permet de faire agir la maison toute seule, depuis la tablette ou l'application
de bureau, sans ouvrir Home Assistant.

- Un **mode** est un bouton qui règle plusieurs appareils d'un coup. *Départ* : fermer ces volets, laisser
  ceux-là entrouverts, éteindre les lumières, fermer la porte de garage.
- Un **horaire** agit tout seul. *Pompe de la piscine* : allumée à 6 h, éteinte à 8 h.

Tout se crée et se modifie dans l'interface : appuyez sur **+ Mode** ou **+ Horaire**, donnez un nom,
dites quand il agit, puis choisissez ce que fait chaque appareil. Un appareil auquel vous ne touchez pas est laissé tel quel.

Sur les pages Éclairage, Volets et Extérieur, la carte d'un appareil piloté par une automatisation porte une
pastille (par exemple *06:00 → 08:00* sur la pompe). Appuyez dessus pour ouvrir l'automatisation ;
s'il y en a plusieurs, l'onglet s'ouvre sur celles de cet appareil.

## Quand un horaire agit

| | |
|---|---|
| **Heure** | À heure fixe. Avec une heure de fin, c'est une plage : ce qui a été allumé s'éteint à la fin (et l'inverse). Les volets et les scènes ne bougent pas à la fin. |
| **Soleil** | Au lever ou au coucher du soleil, ou jusqu'à une heure avant ou après. |
| **Présence** | Quand la dernière personne quitte la maison, ou quand la première rentre. Les personnes sont celles de `people` dans `paddock.yaml`. |
| **Capteur** | Quand un capteur passe à *Détecté* ou à *Rien*, aussitôt ou après y être resté 1, 5, 15 ou 30 minutes. *Présence Bureau : rien depuis 5 min* : éteindre le bureau. Proposé seulement si `paddock.yaml` nomme un capteur : voir [Les capteurs](#les-capteurs). |

Chacun peut être limité à certains jours de la semaine, et mis en pause avec son interrupteur sans être supprimé.

## Seulement si… (conditions)

Un horaire peut porter une ou plusieurs conditions, vérifiées au moment où il se déclenche.
*Au coucher du soleil, seulement si personne n'est à la maison* : fermer les volets.
*Quand quelqu'un rentre, seulement s'il fait nuit* : allumer l'entrée.
*À 22 h, seulement si la porte de garage est ouverte* : la fermer.

| | |
|---|---|
| **Personne à la maison** / **Quelqu'un à la maison** | Compté sur les personnes de `people` dans `paddock.yaml`. Sans personne dans ce fichier, la condition n'est pas proposée. |
| **Il fait jour** / **Il fait nuit** | Le soleil au-dessus ou au-dessous de l'horizon, à la position de la maison dans Home Assistant. |
| **Entre deux heures** | De la première à la seconde ; *22:00 → 06:00* passe par minuit. |
| **Appareil ou capteur…** | La liste des appareils passe en mode « Seulement si ces appareils sont… » : *Allumé* ou *Éteint* pour une lumière, un appareil ou le chauffage, *Ouvert* ou *Fermé* pour un volet, le portail ou la porte de garage. Huit appareils au plus. **Retour aux actions** ramène la liste à ce que font les appareils. |

- **Toutes à la fois** ou **Au moins une** : à partir de deux conditions, vous choisissez s'il les faut toutes
  (*personne à la maison ET il fait nuit*) ou si une seule suffit (*personne à la maison OU volet du salon ouvert*).
- Un volet entrouvert ou en mouvement n'est pas « fermé ». Un appareil qui ne répond pas n'est ni allumé ni
  éteint : sa condition est fausse.
- Seuls les appareils de `paddock.yaml` peuvent servir de condition, comme pour les actions. Le portail ne peut
  qu'être fermé par une automatisation, mais on peut demander s'il est ouvert.
- Une condition du même genre que le déclencheur n'est pas proposée : « quand tout le monde est parti, si
  personne n'est à la maison » ne dit rien de plus. Un mode (bouton) n'a pas de condition : on a appuyé.
- Pour une plage horaire, les conditions sont vérifiées au début. Si la plage ne démarre pas, rien ne se
  passe à la fin non plus ; si elle a démarré, elle se termine même si les conditions ont changé entre-temps.
- Ce qui ne peut pas être su (une maison sans position, par exemple) compte comme faux : dans le doute,
  une automatisation ne fait rien.
- Un capteur peut aussi être une condition : *Détecté* ou *Rien*, dans la même liste que les appareils, huit au plus. Un capteur
  qui ne répond pas n'est ni l'un ni l'autre : sa condition est fausse.
- Dans la liste, les conditions sont écrites sous le moment : *si personne à la maison*,
  *de nuit, Porte de garage : ouvert*, et avec « ou » quand une seule suffit.

## Les capteurs

Un horaire peut partir d'un capteur, ou en faire une condition. Seuls les capteurs que `paddock.yaml` nomme sont
proposés ; une automatisation ne peut en écouter aucun autre :

- les détecteurs de présence déjà associés à une lumière (`lighting.lights[].presence`), sous le nom *Présence* suivi du nom de la lumière (ou de la pièce quand plusieurs lumières partagent le détecteur) ;
- les capteurs « personne » des caméras (`cameras.list[].person`), sous le nom *Personne* suivi du nom de la caméra ;
- ceux que vous ajoutez dans `automations.sensors` : une porte, une fenêtre, un détecteur de mouvement… avec, si
  vous voulez, ses deux états en clair (`on: Ouverte`, `off: Fermée`).

Ce sont des capteurs à deux états (`binary_sensor`, ou un `input_boolean`). Un capteur qui cesse de répondre puis
revient dans le même état ne déclenche rien, et un délai en cours s'arrête dès que le capteur change d'avis.
Modifier une automatisation remet à zéro les délais en cours.

## Ce que peuvent faire les appareils

| Appareil | Choix |
|---|---|
| Chauffage (le thermostat de `home.climate`) | Chauffer, Auto (son propre programme), éteindre. Avec *Chauffer* : un de ses réglages (Hors-gel, Éco, Confort, Boost) ou une température, selon ce que le thermostat accepte. |
| Lumières qui varient | Allumer, luminosité, éteindre. La luminosité se règle avec − / + de 5 % à 100 %, dans l'éditeur ; à la fin d'une plage, la lumière s'éteint, comme avec *Allumer*. |
| Autres lumières, appareils extérieurs, ampli | Allumer, éteindre |
| Toute lumière ou prise que l'automatisation allume | Sous les jours, *Éteindre après* : jamais, 1, 5, 15 ou 30 min. Ces appareils s'éteignent autant de minutes après le début de l'automatisation. |
| Volets | Ouvrir, entrouvert (20 %), 50 %, fermer |
| Scènes | Activer |
| Portail ou porte de garage | Fermer seulement |

Seuls les appareils déjà présents dans `paddock.yaml` sont proposés. Une automatisation peut fermer le portail
mais jamais l'ouvrir : rien n'ouvre la maison tout seul. Cela vaut pour `home.gate` et pour chaque entrée de
`home.gates`, et seul un portail dont la `command` est un **cover** peut être fermé : un interrupteur, un script ou un
bouton envoie une impulsion, qui ouvrirait un portail fermé ; un tel portail n'est donc pas proposé (même si le même
interrupteur figure aussi ailleurs dans `paddock.yaml`).

*Bureau, le mercredi à 06:30* : Chauffer, Confort. Avec une heure de fin, le chauffage démarré s'arrête à la fin
de la plage (et un chauffage arrêté pour la plage rechauffe ensuite, avec le réglage qu'il a). Comme condition,
le chauffage est *Allumé* dans tous ses modes sauf l'arrêt.

## Bon à savoir

- Les automatisations sont gardées et exécutées par l'intégration Paddock, dans Home Assistant : elles
  fonctionnent tablette éteinte, et tous les écrans (tablette, application de bureau) montrent la même liste.
- Ce ne sont pas des automatisations Home Assistant : elles n'apparaissent pas dans sa page *Automatisations*.
  Celles de Home Assistant continuent de fonctionner à côté.
- Si Home Assistant est arrêté à l'heure d'un horaire, cette exécution est sautée.
- Tout écran connecté peut les créer et les modifier : voir [security.md](security.md).
- Il faut la version 0.4.0 ou plus de l'intégration, la 0.5.0 pour les conditions, la 0.7.0 pour les capteurs, la 0.8.0 pour le chauffage et la 0.10.0 pour la luminosité et l'extinction après un délai
  (redémarrez Home Assistant après la mise à jour). Avec une intégration plus ancienne, l'interface prévient que les conditions n'ont pas été gardées.
