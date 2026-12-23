# Notifications on your phones

Home Assistant itself tells your phones, even when every app is closed: the alarm, someone at the door, someone
seen by a camera, the gate left open, a low battery. Two kinds of phones can be told, side by side:

| | iPhone with the **Paddock app** | Phone with the **Home Assistant app** |
|---|---|---|
| How | through the Paddock push relay, encrypted for that phone | through Home Assistant's own `notify.mobile_app_…` |
| Needs | integration 0.13.0, the iPhone app (build 8 or later), notifications allowed | integration 0.12.0, the Home Assistant app signed in to the home |
| Camera picture | yes (doorbell, someone seen) | yes |

Choose one per phone: ticking both for the same phone sends everything twice.

## Set it up

1. **The integration, 0.13.0 or later.** Update it with HACS, then restart Home Assistant
   ([install.md](install.md)).
2. **The iPhone app.** Sign in to the home, and allow notifications when it asks. If you declined: iPhone
   **Settings › Notifications › Paddock**. From then on the iPhone registers itself with Home Assistant at each
   launch: nothing to copy or type.
3. **Choose what each phone hears**, on the tablet or in the iPhone app (the same settings everywhere):
   - **Automations › Alarm › Settings › Tell these phones**: a detection, the alarm, arming by itself
     ([alarm.md](alarm.md#telling-the-phones));
   - **Automations › Alarm › Notifications** (a bell on the iPhone): someone rings, a camera sees someone, the gate
     left open, a low battery. Only what `paddock.yaml` names is offered
     ([alarm.md](alarm.md#the-homes-other-notifications)).
4. **Send a test**, then **Save**.

## What a tap opens (Paddock iPhone app)

- **Someone seen by a camera:** the event of that detection, with its video, else its picture. A video still being
  recorded appears as soon as it is ready. A button to the live view stays there.
- **The doorbell:** the live view, to answer at once.

It needs the folder of events (`cameras.eventsRoot`, see [modules.md](modules.md)); without it, or when nothing is
found, the tap opens the live view. With the eufy integration, a camera **without a HomeBase** only has a video if an
automation records it at the detection (the `eufy_home_security.record` action); otherwise the event shows the picture.

## When it does not work

| What you see | Why, and what to do |
|---|---|
| The iPhone is not in the list | Notifications not allowed (iPhone Settings), the app not opened since, or an integration older than 0.13.0. Close the app fully, open it again, reopen the settings. |
| The **Notifications** button says the integration is too old | Update it to 0.13.0 and restart Home Assistant. |
| Two notifications for one event | The same phone is ticked twice (Paddock app and Home Assistant app): untick one. |
| Only "Paddock" with no text | The iPhone could not decrypt it (its key changed): open the app once, it registers again. |
| Nothing after many alerts | Each phone gets at most 30 an hour from a home (the alarm always gets through), and a doorbell rung again within 30 seconds tells once. |

## What the relay sees

Apple only lets the app's owner send notifications to its iPhones. The Paddock relay (`push.pad.how`, a Cloudflare
Worker, code in [`server/push-relay`](../../server/push-relay)) holds that key, so that no home has to. Each iPhone
makes its own key and gives it only to its own Home Assistant; every notification is encrypted for that phone
before it leaves the home. The relay and Apple only see an opaque blob and the title "Paddock". The relay keeps
nothing, and refuses more than 20 notifications a minute to one phone.

To run your own relay: deploy `server/push-relay` (see its README) with your own Apple key, then point the app
(`HomeConfig.pushRelay`) and the integration (environment variable `PADDOCK_PUSH_RELAY`) at it.

## On Android, or a browser

The Paddock phone page ([phone.md](phone.md)) is a web page and cannot be notified. Use the Home Assistant app on
those phones: the same settings choose them.
