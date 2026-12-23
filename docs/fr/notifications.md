# Les notifications sur vos téléphones

Home Assistant prévient lui-même vos téléphones, même quand toutes les apps sont fermées : l'alarme, quelqu'un à la
porte, quelqu'un vu par une caméra, le portail resté ouvert, une pile faible. Deux sortes de téléphones peuvent être
prévenues, côte à côte :

| | iPhone avec l'**app Paddock** | Téléphone avec l'**app Home Assistant** |
|---|---|---|
| Comment | par le relais Paddock, chiffré pour ce téléphone | par `notify.mobile_app_…` de Home Assistant |
| Il faut | l'intégration 0.13.0, l'app iPhone (build 8 ou plus), les notifications autorisées | l'intégration 0.12.0, l'app Home Assistant connectée à la maison |
| Image de la caméra | oui (sonnette, quelqu'un vu) | oui |

Choisissez l'une ou l'autre pour un même téléphone : cocher les deux envoie tout en double.

## Mise en place

1. **L'intégration, 0.13.0 ou plus.** Mettez-la à jour avec HACS, puis redémarrez Home Assistant
   ([install.md](install.md)).
2. **L'app iPhone.** Connectez-la à la maison, et autorisez les notifications quand elle le demande. Si vous avez
   refusé : **Réglages › Notifications › Paddock** sur l'iPhone. Ensuite l'iPhone s'inscrit tout seul auprès de
   Home Assistant à chaque lancement : rien à copier ni à taper.
3. **Choisissez ce que chaque téléphone reçoit**, sur la tablette ou dans l'app iPhone (les mêmes réglages partout) :
   - **Automatisations › Alarme › Réglages › Prévenir ces téléphones** : une détection, l'alarme, l'armement tout
     seul ([alarm.md](alarm.md#prévenir-les-téléphones)) ;
   - **Automatisations › Alarme › Notifications** (une cloche sur l'iPhone) : on sonne, une caméra voit quelqu'un,
     le portail resté ouvert, une pile faible. Seul ce que `paddock.yaml` nomme est proposé
     ([alarm.md](alarm.md#les-autres-notifications-de-la-maison)).
4. **Envoyez un essai**, puis **Enregistrer**.

## Ce qu'ouvre un appui (app iPhone Paddock)

- **Quelqu'un vu par une caméra :** l'événement de cette détection, avec sa vidéo, sinon sa photo. Une vidéo
  encore en cours d'enregistrement apparaît dès qu'elle est prête. Un bouton **Voir en direct** reste proposé.
- **La sonnette :** le direct, pour répondre tout de suite.

Il faut le dossier des événements (`cameras.eventsRoot`, voir [modules.md](modules.md)) ; sans lui, ou si rien n'est
trouvé, l'appui ouvre le direct. Avec l'intégration eufy, une caméra **sans HomeBase** n'a de vidéo que si une
automatisation l'enregistre à la détection (action `eufy_home_security.record`) ; sinon l'événement montre la photo.

## Quand ça ne marche pas

| Ce que vous voyez | Pourquoi, et quoi faire |
|---|---|
| L'iPhone n'est pas dans la liste | Notifications non autorisées (Réglages de l'iPhone), app pas rouverte depuis, ou intégration plus ancienne que 0.13.0. Fermez complètement l'app, rouvrez-la, rouvrez les réglages. |
| Le bouton **Notifications** dit que l'intégration est trop ancienne | Mettez-la en 0.13.0 et redémarrez Home Assistant. |
| Deux notifications pour un même événement | Le même téléphone est coché deux fois (app Paddock et app Home Assistant) : décochez-en un. |
| Seulement « Paddock », sans texte | L'iPhone n'a pas pu la déchiffrer (sa clé a changé) : ouvrez l'app une fois, il se réinscrit. |
| Plus rien après beaucoup d'alertes | Chaque téléphone reçoit au plus 30 notifications par heure d'une maison (l'alarme passe toujours), et un coup de sonnette répété dans les 30 secondes ne prévient qu'une fois. |

## Ce que voit le relais

Apple ne laisse que le propriétaire de l'app envoyer des notifications à ses iPhone. Le relais Paddock
(`push.pad.how`, un Worker Cloudflare, code dans [`server/push-relay`](../../server/push-relay)) détient cette clé,
pour qu'aucune maison n'ait à la détenir. Chaque iPhone crée sa propre clé et ne la donne qu'à son Home Assistant ;
chaque notification est chiffrée pour ce téléphone avant de quitter la maison. Le relais et Apple ne voient qu'un
bloc illisible et le titre « Paddock ». Le relais ne garde rien, et refuse plus de 20 notifications par minute vers
un même téléphone.

Pour votre propre relais : déployez `server/push-relay` (voir son README) avec votre clé Apple, puis indiquez-le à
l'app (`HomeConfig.pushRelay`) et à l'intégration (variable d'environnement `PADDOCK_PUSH_RELAY`).

## Sur Android, ou dans un navigateur

La page téléphone de Paddock ([phone.md](phone.md)) est une page web : elle ne peut pas recevoir de notifications.
Utilisez l'app Home Assistant sur ces téléphones : les mêmes réglages les choisissent.
