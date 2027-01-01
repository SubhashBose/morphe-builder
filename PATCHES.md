# Patch choices (ReVanced → Morphe)

Patch bundles used by `patch.sh`:

| App | Bundle | Supported versions (Dec 2026) |
|---|---|---|
| YouTube | [MorpheApp/morphe-patches](https://github.com/MorpheApp/morphe-patches) | 21.35.448, 21.30.216, 21.28.208, 21.23.492, 20.26.46 |
| YouTube Music | [MorpheApp/morphe-patches](https://github.com/MorpheApp/morphe-patches) | 9.35.54, 9.30.53, 9.15.51 |
| Google Photos | [RookieEnough/De-Vanced](https://github.com/RookieEnough/De-Vanced) (community bundle) | 7.92.0.977185651, 7.80.0.929302933 |
| MyGate (`com.mygate.user`) | [bufferk/morphe-patches](https://github.com/bufferk/morphe-patches) (community bundle) | 7.38.2 |
| Spotify (`com.spotify.music`) | [k4z3x0r/kazexor-patches](https://github.com/k4z3x0r/kazexor-patches) (community bundle, KazeXor Patches — k4z3x0r) | 9.2.8.2987 |
| Truecaller (`com.truecaller`) | [bufferk/morphe-patches](https://github.com/bufferk/morphe-patches) (community bundle) | 26.10.6 |
| Proton VPN, F-Droid version (`ch.protonvpn.android.reproducible`) | [hxreborn/morphe-patches](https://github.com/hxreborn/morphe-patches) (community bundle) | 5.22.38.0, 5.22.3.0 |
| Wispr Flow (`com.wispr.flowapp`) | [XBadFellaX/BadFella-Patches](https://github.com/XBadFellaX/BadFella-Patches) (community bundle) | 2.9.1, 2.9.0 |

Check the current list with:

```sh
java -jar morphe-desktop-*-all.jar list-versions --patches <bundle>.mpp -f <package>
java -jar morphe-desktop-*-all.jar list-patches --patches <bundle>.mpp -f <package> --with-options
```

Unlike older ReVanced, almost every Morphe "Hide …" / feature patch only adds a
setting that is **off** until you turn it on in the app. Disabling such a patch
only removes the setting from the menu.

`patch.sh` stops with an error when an `-e`/`-d` name is not in the bundle (Morphe
itself ignores unknown names), so a renamed patch is noticed instead of silently
coming back.

## YouTube: patches disabled before, and what they map to

| ReVanced (old CI) | Morphe | Now |
|---|---|---|
| Theme (`-d` normal, `-e` black) | Theme | `-d` normal; black: `-e` with `darkThemeColor=@android:color/black` |
| Custom branding (`customName`, `customIcon`) | Custom branding (same option keys) | enabled; icon files copied to `morphe_adaptive_*_custom.png`, notification and themed icons added from `icons/youtube/` |

**youtube_legacy** is the youtube build pinned to YouTube **21.23.492** (`"version"` in
`builds.json`), for Android 9 devices such as Fire OS 7 tablets: the Morphe patches give
YouTube 21.28.208 and newer minSdk 29 (Android 10), which Android 9 refuses to install
("There was a problem parsing the package"); 21.23.492 needs minSdk 28 (Android 9), 20.26.46
minSdk 26 (Android 8). Its stock apk `YouTube-21.23.492.apk` is in the `stock-youtube` release.
When the patches drop 21.23.492, only-new stops building it (its last release stays on the
page) and `--list-versions` marks it "pin not supported"; building it anyway then needs force.
| External downloads | Downloads (also adds in-app download) | disabled |
| Hide autoplay button, Hide captions button, Hide player buttons | Hide player overlay buttons (one patch for all of them, plus cast button) | disabled |
| Hide endscreen cards | Hide end screen cards | disabled |
| Hide info cards | Hide info cards | disabled |
| Hide video action buttons | Hide video action buttons | disabled |
| Disable Shorts on startup | Disable Shorts resuming on startup | disabled |
| Hide Shorts components | Hide Shorts components | disabled |
| Hide timestamp | Hide timestamp | disabled |
| Wide searchbar | Wide search bar | disabled |
| Enable debugging (`patch.sh`) | Enable debugging | disabled |
| Hide album cards, Hide breaking news shelf, Hide filter bar, Hide email address | part of **Hide layout components** (covers many more items) | kept: disabling would remove all its other settings |
| Hide seekbar, Disable fine scrubbing / precise seeking gesture, Enable slide to seek | part of **Seekbar** (also seekbar thumbnails, tap to seek, live-stream seeking) | kept |
| Restore old video quality menu | part of **Video quality** (also default quality) | kept |
| Announcements | no Morphe equivalent | — |
| Spoof client (`-e`) | Spoof video streams | enabled by default |

## Default settings (custom patch)

`custom-patches/` holds our own **Default settings** patch, applied when
`default-settings/<app>.txt` exists. It changes the defaults of Morphe in-app settings:

YouTube (`default-settings/youtube.txt`):

| Setting | Morphe default | Ours |
|---|---|---|
| `morphe_check_environment_warnings_issued` (hidden: "patched on another device / days ago" warning) | warns on the first 2 launches | never (`2`); optional `?` key |
| `morphe_gms_core_update_dialog_ignored_version` (hidden: "Your MicroG is outdated" dialog on app start) | empty: shows for every newer MicroG-RE release | `999.999.999`: never; optional `?` key |
| `morphe_header_logo` (Appearance › Header logo) | DEFAULT | PREMIUM |
| `morphe_swipe_left_zone` (Gestures › Swipe controls › Left swipe gesture) | OFF | BRIGHTNESS |
| `morphe_swipe_right_zone` (Gestures › Swipe controls › Right swipe gesture) | OFF | VOLUME |
| `morphe_swipe_lowest_value_enable_auto_brightness` (Enable auto-brightness gesture) | off | on |
| `morphe_glass_menus` (Appearance › Glass menus › Enable glass menus) | off | on |
| `morphe_hide_get_premium_button` (Ads › Hide get Premium button) | off | on |
| `morphe_splash_screen_style` (Appearance › Startup animation) | depends on the YouTube version | `DISABLED` |
| `morphe_sb_sponsor` (SponsorBlock › Sponsor) | Skip automatically once (`skip-once`) | Show a skip button (`manual-skip`) |
| `morphe_sb_preview` (SponsorBlock › Preview/Recap) | Disable (`ignore`) | Show a skip button (`manual-skip`) |
| `morphe_sb_filler` (SponsorBlock › Filler Tangent/Jokes) | Disable (`ignore`) | Show a skip button (`manual-skip`) |

YouTube Music (`default-settings/youtube-music.txt`):
`?morphe_check_environment_warnings_issued = 2`,
`?morphe_gms_core_update_dialog_ignored_version = 999.999.999` (no MicroG update dialog) and
`morphe_splash_screen_style = DISABLED` (Appearance › Startup animation off, as in YouTube).
Morphe does not run the environment check at the moment, so that one only matters if a later
version turns it back on. The Photos (De-Vanced) build has no such warning.

## Custom app name (custom patch)

`custom-patches/` also has **Custom app name** (off unless `app_name` is set), which sets the
launcher name of apps whose bundle has no **Custom branding** patch.

| App | Name | How |
|---|---|---|
| YouTube | YouTube Premium | Custom branding `customName` |
| YouTube Music | YT Music Premium | Custom branding `customName` |
| Google Photos | Photos Premium | Custom app name (`app_name`) |
| MyGate | mygate Premium | Custom app name (`app_name`) |
| Spotify | Spotify Premium | Custom app name (`app_name`) |
| Proton VPN | not renamed | - |
| Wispr Flow | Wispr Flow Premium | Custom app name (`app_name`) |

## YouTube Music and Google Photos

Bundle defaults, plus the app names above.

* Music: all default patches (Hide ads, SponsorBlock, Return YouTube Dislike,
  Discord Rich Presence, Scrobbling, Downloads, …).
* Photos (De-Vanced): GmsCore support, Spoof features (Pixel unlimited backup),
  Fix selected account persistence. Off by default: Enable DCIM folders backup control,
  Clone app.

## MyGate

bufferk/morphe-patches has one patch, "MyGate" (with its parts "MyGate Flutter Premium" and
"MyGate Hide Ads"): unlocks premium, removes ads, and fixes notifications and e-Intercom.
For notifications it sends MyGate's original signing certificate (SHA-1 `AAB7E367…6987`) to
Firebase Installations, which otherwise rejects the re-signed app so it never gets a push token.
There is no GmsCore patch: the app keeps `com.mygate.user` and uses the phone's real Google Play
services, not MicroG-RE. Uninstall the official app (or an older patched build of a newer
version) first.

It was switched from tokudai-vs/tokudai-patches, whose builds showed no notifications; that
bundle used MicroG-RE but did not fix the certificate check.

## Spotify

**Not built by CI for now** (it is not in `builds.json`). Patch it by hand with
`what_to_patch=spotify ./patch.sh`. To build it again, add
`{ "name": "spotify", "app": "spotify", "args": "", "app_name": "Spotify Premium" }` to
`builds.json`, a `spotify` checkbox to `ci.yml`'s inputs, and uncomment it in `.woodpecker.yml`.

[KazeXor Patches — k4z3x0r (https://github.com/k4z3x0r/kazexor-patches)](https://github.com/k4z3x0r/kazexor-patches),
49 Spotify patches, 46 on by default: ad and upsell removal (in-app promos, audio-ad slots and
muting, Home/Browse and playlist ads, Premium tab and banners), sleep timer, EQ, lyrics tools,
listening stats, widgets, Android Auto and more. They are set up in Spotify's settings, in the
**Aurora** settings hub; the full list is in the bundle's
[PATCHES.md](https://github.com/k4z3x0r/kazexor-patches/blob/main/PATCHES.md#spotify-comspotifymusic).
Off by default:

- **Spotify clone package**: would install beside the official app under another package name;
- **Custom Spotify app name**: not needed, the launcher name comes from our **Custom app name**
  patch (`"app_name": "Spotify Premium"` in `builds.json`);
- **True Black OLED Audio Surface**: add `-e 'True Black OLED Audio Surface'` to the spotify
  `args` in `builds.json` to turn it on.

Only Spotify **9.2.8.2987** is supported (bundle v1.167.1): upload `Spotify-9.2.8.2987.apk` to the
`stock-spotify` release, or patch.sh fetches it with apkget (see README). **Restore Spotify APK
Signature** makes Spotify's own signature checks pass on our re-signed build. The app keeps
`com.spotify.music` and needs no MicroG: uninstall the official Spotify first (this deletes its
downloads), then sign in again. A build from the earlier spicetify bundle (9.2.4.2644) signed
with the same keystore updates in place.

The bundle's license (GPL-3.0 with §7(b) terms) asks for the credit line above in the README and
in the release notes of distributed apks.

## Truecaller

**Not built by CI** (it is not in `builds.json`): patch it by hand with
`what_to_patch=truecaller ./patch.sh`, or add it back to `builds.json` (with
`"app_name": "Truecaller Premium"`), the CI checkbox and the `PAGE_APPS` of
`push-release-pages.yml` to build it again.

[bufferk/morphe-patches](https://github.com/bufferk/morphe-patches) (the MyGate bundle, GPL-3.0)
has 7 Truecaller patches, all on by default and used as they are: **Enable premium
features** (client-side premium features), **Mock premium** (premium badge and UI), **Hide
ads** (after-call screen and caller-ID overlay), **Hide 'Get Premium' banners**, **Hide
premium upgrade prompts**, **Remove Premium UI** (the Premium tab and profile row) and
**Disable analytics** (CleverTap event tracking).

Supported: **26.10.6**. Upload `Truecaller-26.10.6.apkm` (Truecaller ships as a bundle) to the
`stock-truecaller` release, or patch.sh fetches it with apkget. There is no GmsCore patch, like
MyGate: the app keeps `com.truecaller` and uses the phone's real Google Play services, not
MicroG-RE. Uninstall the official Truecaller first.

It was switched from heval99/Heval-Morphe-Patches (40 patches, Truecaller 26.48.7).

## Proton VPN

[hxreborn/morphe-patches](https://github.com/hxreborn/morphe-patches) "Proton VPN (F-Droid)":
19 patches, used with their defaults. On (17): unlocks for free plans (NetShield, split
tunneling, custom DNS, LAN connections, profiles, connection preferences), no wait between
server changes, free server locations, guest mode, Pause VPN, split tunneling rules, AMOLED
theme, accent color, Material 3 switches, no telemetry, upgrade promotions or update prompts.
Off: **Floating navigation bar** and **Hide real IP address**; turn them on with `-e` in the
protonvpn `args` in `builds.json`.

F-Droid has two Proton VPN packages. The bundle's F-Droid version is
[`ch.protonvpn.android.reproducible`](https://f-droid.org/packages/ch.protonvpn.android.reproducible/),
signed by Proton. The other, [`ch.protonvpn.android`](https://f-droid.org/packages/ch.protonvpn.android/),
is signed by F-Droid; in the bundle that package name stands for the Play Store app.

The stock apk is `ProtonVPN-<version>.apk` in the `stock-protonvpn` release, if there is one,
else it is fetched from F-Droid. It is one apk for all CPU types, for Android 8 and newer. It
needs no MicroG. Uninstall the F-Droid app with the same package first; the Play Store app can
stay.

## Wispr Flow

[XBadFellaX/BadFella-Patches](https://github.com/XBadFellaX/BadFella-Patches) (GPL-3.0) has 5
Wispr Flow patches, all on by default and used as they are: **Unlimited words** (no weekly word
limit), **Unlock Pro status**, **Dark mode**, **Voice input method** (Wispr Flow as a system
voice input, for a keyboard's mic key) and **Play Store install source** (needed: the app's
Play licensing check otherwise rejects a re-signed build). To turn one off, e.g. dark mode, add
`-d 'Dark mode'` to the wisprflow `args` in `builds.json`.

Supported: **2.9.1** and **2.9.0** (bundle v3.2.1), for Android 13 and newer. Wispr Flow ships as
a bundle: upload `WisprFlow-2.9.1.apkm` to the `stock-wisprflow` release, or patch.sh fetches it
with apkget. The app keeps `com.wispr.flowapp` and needs no MicroG. Uninstall the official Wispr
Flow first.

## Installing

Morphe builds use new package names (`app.morphe.android.youtube`,
`app.morphe.android.apps.youtube.music`), so they install next to the old
ReVanced apps instead of updating them. They need GmsCore; the CI ships
[MicroG-RE](https://github.com/MorpheApp/MicroG-RE) (`app.revanced.android.gms`,
so an installed ReVanced GmsCore keeps working too).

## YouTube notification and themed icons

`YouTube-IconSet.zip` has only the launcher PNGs. Without a notification icon Morphe shows its own
logo in the status bar, so CI copies two vector icons from `icons/youtube/` into the set's
`drawable/` folder. Both are traced from the icon set's own foreground, so they match it:
`morphe_notification_icon_custom.xml` is the round icon as a white disc with the YouTube logo cut
out, and `morphe_adaptive_monochrome_custom.xml` (Android's themed icons) is the logo alone, at the
same size and place as in the launcher icon. Edit them there; nothing needs re-uploading.

## YouTube Music icon

The Music build uses its own sky-blue icon (`customIcon='./YTMusic-IconSet'`), drawn in
`icons/yt-music/` (SVG layers plus vector monochrome and notification icons).
To change it, edit the SVG/XML files and rebuild the zip, then upload it to the `resources`
release, next to `YouTube-IconSet.zip`:

```bash
icons/yt-music/build.sh        # writes YTMusic-IconSet.zip here; needs rsvg-convert and zip
```

