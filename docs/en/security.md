# Accounts, security and access from outside

## What is where

- **The app** (`/local/paddock/…`) is readable by anyone on your network without signing in — like everything
  in Home Assistant's `www` folder. This is why it contains nothing about your home.
- **`paddock.yaml`** is only sent over Home Assistant's signed-in connection, by the Paddock integration.
  Any signed-in user can read all of it, administrator or not — including keys referenced with `!secret`
  (the RAWG key). Do not put anything there that a member of the household should not see.
- **Automations** (schedules and modes) can be created and changed by any signed-in screen, administrator or not.
  They can only act on the devices listed in `paddock.yaml`, and can close the gate but never open it.
- **The alarm** can be armed by any signed-in screen. Disarming it takes its code when there is one; only a hash
  of the code is kept in Home Assistant, and its settings can only be changed while disarmed (see [alarm.md](alarm.md)).
- **Notifications to iPhones of the Paddock app** go through the Paddock relay, encrypted on the way for each phone
  with a key that only the phone and your Home Assistant have: the relay and Apple see the title "Paddock" and
  nothing else (see [notifications.md](notifications.md#what-the-relay-sees)). Any signed-in screen can choose
  which phones are told.
- **The password** typed in Paddock's sign-in screen only goes to your Home Assistant and is never stored.
  In exchange Home Assistant creates a token in the name of the device ("Paddock · tablet · date"), long-lived
  (10 years), listed in the profile of the account: **Security → Long-lived access tokens**.
- **Paddock's sign-in screen** only exists where Home Assistant answers it: a page served by Home Assistant itself
  (`/local/paddock.html`) and the desktop app. Anywhere else, and for an account that signs in another way than
  a name and a password, Paddock hands over to Home Assistant's own sign-in page.
- **That token**, or the one you paste yourself, is stored on that device only (browser storage).
  Someone holding the unlocked device has the rights of that account.

## One account per screen, without administrator rights

A wall tablet is in a corridor: give it an account that cannot change Home Assistant.

1. Home Assistant → **Settings → People → Users → Add user**. Name it for the screen (e.g. *Tablet*),
   leave **Administrator** off.
2. On the tablet, sign Paddock in with the name and password of that user.

### Moving the tablet to its own account, from a distance

If the tablet is already signed in with an administrator account, you do not need to touch it.
From anywhere, as an administrator, call:

```yaml
action: paddock.assign_account
data:
  user: Tablet
```

The tablet notices, asks Home Assistant for a token for that user, stores it and reloads. Rules:

- only an administrator can call the service, and the target user must not be an administrator;
- only a device currently signed in as an administrator can claim the token, once, within 10 minutes;
- the token is long-lived (10 years) and appears in that user's profile, where you can revoke it.

Afterwards, delete the administrator token the tablet was using (your profile → Security).
The desktop app ignores this service: a computer keeps the account you signed it in with.

## Access from outside your home

**Do not forward a port of your router to Home Assistant** to use Paddock from outside: that exposes it to the
whole internet.

Use a private network instead. With [Tailscale](https://tailscale.com) (free for personal use):

1. Install the **Tailscale** app in Home Assistant and sign in.
2. In its configuration, advertise your home network as a subnet route (e.g. `192.168.1.0/24`).
3. In the Tailscale admin console, approve that route for the Home Assistant machine and disable key expiry for it.
4. Install Tailscale on your phone or laptop and sign in with the same account.

Your devices then reach Home Assistant at its usual home address from anywhere, with nothing open to the internet.
Home Assistant Cloud (Nabu Casa) also works: use its address in Paddock's setup screen.

## Two homes

A screen that switches between two homes ([install.md](install.md#add-a-second-home)) holds a token of **both**: the
two Paddocks keep their own, and the dot keeps one more for the other home. So:

- use an account that is **not** an administrator in each home;
- prefer `https` for both, especially from one home to the other;
- if the screen is lost, delete its tokens in both homes.

The second connection reads: it only acts when you press a button under the other home's doorbell camera.
Paddock accepts a sign-in coming back from Home Assistant only when that screen asked for it.

**Connect to …** makes the other home create a token for this screen. It gives it only after a touch on **Allow**, only
to the address its own `paddock.yaml` declares, and after the `#` of the address, which is not sent to a server. The
token has the rights of the account signed in there.

## If a device is lost

Home Assistant → the profile of the account that device used → **Security** → **Long-lived access tokens** →
delete the one that bears its name ("Paddock · phone · …", with the date it signed in).
The device then asks to sign in again; the other screens are not affected.
If it was on Tailscale, remove it in the Tailscale admin console too.
