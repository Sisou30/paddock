# Paddock on a phone

The address of the wall tablet also works on a phone: `http://<your-home-assistant>:8123/local/paddock.html`.
On a narrow screen held upright, Paddock shows a layout made for one hand; nothing has to be configured.

## What changes

- **Tabs at the bottom, then More**: the screens of `navigation.phone`, as many as you want (else the first four of the
  home); past four the bar scrolls sideways, More staying at its end. More opens the others, and a screen opened from
  there takes More's place while it is open. **Edit** in More chooses the tabs, for every phone of the home
  ([configuration.md](configuration.md)).
  A screen you have not configured is not offered, exactly as on the tablet.
- **Pages scroll.** The home page shows, in one column, what the tablet spreads over its side panel and its home
  screen: the summary of the day, weather, temperatures, heating, gate, shortcuts, music and agenda.
- **Windows rise from the bottom** (weather, agenda, temperature history, automation editor, film sheet, camera);
  a tap above a window closes it.
- **A finger on the Energy page's day chart** reads the half hour under it: its production and its consumption. The same on the tablet and in the iPhone app.
- **Sliders answer sideways drags only**, so that a finger can scroll the page from anywhere. A light is still
  switched by a tap on its tile; the heating ruler needs a sideways drag, or the − and + buttons.
- **No screensaver and no night mode**: the phone has its own.

Turn the phone sideways and you get the tablet layout, scaled down. To force one layout, add `?layout=phone` or
`?layout=tablet` to the address.

In the **iPhone app**, the screens stay upright; only a camera's live view turns with the phone: sideways, the picture
fills the screen with the name, the sound and close buttons and your camera buttons over it.

## Signing in

The first time, Paddock asks for the username and password of a Home Assistant account, then for the two-factor
code if the account has one. The phone's browser can fill them in if it already saved them for Home Assistant.
The password is not kept: a token in the name of the phone ("Paddock · phone · …") is created in the profile of
the account, and only that stays on the phone. Use a non-administrator account ([security.md](security.md)).

When the account signs in a way this screen does not know, or when Paddock is not served by Home Assistant itself,
the button becomes "Continue on Home Assistant": you sign in on its page, which brings you back to Paddock.
Pasting a long-lived token is still possible ("Use an access token").

## On the home screen, like an app

- **iPhone (Safari)**: Share → Add to Home Screen.
- **Android (Chrome)**: menu → Add to Home screen, or Install app.

Opened from its icon, Paddock takes the whole screen, without the browser's bars.

## Away from home

Paddock is served by your Home Assistant: it is reachable wherever Home Assistant is. Do not open Home Assistant
to the whole internet for this; [security.md](security.md) describes a private network (Tailscale) that makes the
same address work at home and away. Give Paddock the address that works in both places when it asks for it.

## What it is not

A web page, not a native app: no notifications, no widgets, no CarPlay. The doorbell does not ring on the phone
when Paddock is closed. For notifications, use the Paddock iPhone app or the Home Assistant app: see
[notifications.md](notifications.md).
