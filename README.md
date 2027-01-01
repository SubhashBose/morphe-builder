# morphe-builder

Builds patched YouTube, YouTube Music, Google Photos, MyGate, Proton VPN and Wispr Flow apks with the
[Morphe CLI](https://github.com/MorpheApp/morphe-desktop) and Morphe patch bundles,
on GitHub Actions or by hand.

**What does `patch.sh` do?**

1. downloads the latest Morphe CLI (`morphe-desktop-*-all.jar`) and patches bundle (`.mpp`)
2. asks the bundle which app versions it supports (`list-versions`)
3. picks the newest version the bundle supports and downloads that stock apk from this
   repo's releases (release tag `stock-<app>`, asset `<App>-<version>.apk` or `.apkm`); if it
   is not uploaded, fetches it with apkget (Proton VPN: from F-Droid); if that fails too, it stops (it does not fall
   back to an older version unless `force=1`). It refuses unsupported versions unless `force=1`
4. checks that every patch named in `-e`/`-d` exists, then patches and signs the apk:
   `morphe-<app>-<version>.apk`

Which patches are enabled or disabled, and how they map to the old ReVanced ones,
is described in [PATCHES.md](PATCHES.md).

## deps

- bash, curl, jq
- java 21 or newer (a JDK if you use [default settings](#default-settings))

## usage

```sh
git clone https://github.com/USER/REPO
cd REPO
./patch.sh                                 # youtube
what_to_patch=youtube-music ./patch.sh
what_to_patch=google-photos ./patch.sh
./patch.sh --list-versions                 # supported versions of every app, no patching
```

The apps are in the `APPS` table at the top of `patch.sh` (name, package, stock apk
prefix, patches repo). A row added there can be patched and is listed by `--list-versions`.

### options (environment variables)

| variable | default | meaning |
|---|---|---|
| `what_to_patch` | `youtube` | `youtube`, `youtube-music`, `google-photos`, `reddit`, `mygate`, `spotify`, `truecaller`, `protonvpn`, `wisprflow` or `custom` |
| `apk_version` | newest supported: uploaded, else fetched (apkget or F-Droid), else stop | stock version to patch |
| `apk_filename` | | local stock apk/apkm/xapk/apks; needed for `custom`, skips the download otherwise |
| `apk_repo` | `$GITHUB_REPOSITORY` or `SubhashBose/morphe-builder` | repo whose releases (`stock-<app>`) hold the stock apks |
| `patches_repo` | from the `APPS` table: `MorpheApp/morphe-patches`, `RookieEnough/De-Vanced` (photos), `bufferk/morphe-patches` (mygate, truecaller), `k4z3x0r/kazexor-patches` (spotify), `hxreborn/morphe-patches` (protonvpn), `XBadFellaX/BadFella-Patches` (wisprflow) | GitHub repo of the `.mpp` bundle, or a local `.mpp` file |
| `patches_tag`, `cli_tag` | latest release | pin a patches / CLI release tag, e.g. `v2.5.0` |
| `force` | `0` | `1` = patch a version the bundle does not support: `apk_version` or a local `apk_filename`; without `apk_version`, when the newest supported version is neither uploaded nor fetched, an older uploaded one (the newest supported, else the newest) |
| `output_name` | `<app>` | name in the output file `morphe-<name>-<version>.apk`, e.g. `yt-music` |
| `output_apk` | `morphe-<output_name>-<version>.apk` | output file (whole name) |
| `additional_args` | | extra `morphe patch` arguments |
| `app_name` | | launcher name via our **Custom app name** patch (for apps without **Custom branding**, e.g. photos; needs a JDK) |
| `defaults_file` | `default-settings/<app>.txt` if it exists | in-app setting defaults, see below; `none` = off |
| `apkget_proxy` | | HTTP/SOCKS proxy URL for apkget (`-proxy`); CI uses the `PROXY_ADDRESS` secret |
| `apkget` | `auto` | `auto`: fetch the newest supported version with apkget (protonvpn: from F-Droid) when it is not uploaded (see below); `0`: only uploaded apks |
| `GITHUB_TOKEN` | | avoids GitHub API rate limits |
| `MORPHE_DATA_DIR` | `./morphe-data` | Morphe's data folder (default keystore, temp files) |

#### examples

```sh
# a local apk of any app
what_to_patch=custom apk_filename=reddit.apkm ./patch.sh

# disable / enable patches and set patch options
additional_args="-d 'Downloads' -e 'Custom branding' -OcustomName='YouTube Premium'" ./patch.sh

# sign with your own keystore (Morphe defaults: alias "Morphe", password "Morphe")
additional_args="--keystore=my.keystore --keystore-entry-alias=alias --keystore-entry-password=secret" ./patch.sh

# list patches and supported versions (after a first run downloaded the files)
java -jar morphe-desktop-*-all.jar list-patches --patches MorpheApp_morphe-patches-*.mpp -f com.google.android.youtube --with-options
```

## Default settings

Patch options (`-O`) only change what a patch does while patching. Morphe's in-app
settings (header logo, hide toggles, …) have defaults fixed in Morphe's code; to change
those, list them in `default-settings/<what_to_patch>.txt`:

```
# default-settings/youtube.txt
morphe_header_logo = PREMIUM
```

When that file exists, `patch.sh` builds the small `custom-patches/` bundle (needs a JDK:
`javac`, `jar`) and applies its **Default settings** patch, which changes the default value
of those settings in the app. Keys and possible values are in Morphe's
[Settings.java](https://github.com/MorpheApp/morphe-patches/blob/main/extensions/youtube/src/main/java/app/morphe/extension/youtube/settings/Settings.java);
a key or value that does not exist fails the build, unless the key starts with `?`
(`?key = value`), which skips a key the app does not have. A setting you already changed in the
app keeps your value. Use `defaults_file=path/to/file.txt` for another file, or
`defaults_file=none` to skip it. Works for YouTube and YouTube Music.

## GitHub Actions

- **CI** (`ci.yml`): builds youtube, youtube-black, youtube_legacy, music (youtube-music),
  photos (google-photos), mygate, protonvpn and wisprflow, and downloads [MicroG-RE](https://github.com/MorpheApp/MicroG-RE).
  The builds (name, patch.sh app, extra Morphe arguments, launcher name, whether on the page,
  pinned stock version) are in `builds.json`. **youtube_legacy** is youtube pinned to
  YouTube 21.23.492, the newest the patches support that runs on Android 9 (e.g. Fire OS 7
  tablets; 21.28 and newer need Android 10); its apk is `morphe-youtube_legacy-<version>.apk`;
  a new build there also needs its checkbox in `ci.yml`'s inputs.
  "Run workflow" has optional inputs:
  - a checkbox per app (all ticked by default): unticked apps are not built;
  - **versions**, stock versions per app (patch.sh names) such as `mygate=7.42.0 youtube=21.40.1`.
    A version that is not in the app's `stock-<app>` release is fetched (see below);
    other apps build their newest supported version, see `apk_version`. A build with a pinned
    `"version"` in `builds.json` (youtube_legacy) always builds that one;
  - **force**, to patch versions the bundle does not support. A forced build is not
    guaranteed to work: patches that do not find their code in that version fail or do less;
  - **only-new** (ticked by default, always on in the daily scheduled run): build an app
    only if its patches' newest supported version (a pinned build: its pinned version) is
    newer than the version of its latest
    patched release (or it has none, or its patches name no
    versions); apps named in **versions** are always built (except pinned builds). MicroG-RE is downloaded only if
    its latest version is not released yet. The comparison is in the run's summary
    (`./patch.sh --outdated-builds` lists the same builds locally);
  - **delete-artifacts** (ticked by default): once the apks are in the releases, the run's
    artifacts are deleted. Untick it to keep them, e.g. for Push release below;
  - **push-pages** (unticked by default, always on in the daily scheduled run): once the
    builds are done, start Push release pages if the run released anything.

  Each build (and MicroG-RE) is published as its own release in this repo, see
  [Build releases](#build-releases). A scheduled run that released anything (or a manual
  run with **push-pages** ticked) then starts Push release pages. Secrets: `REVANCED_CREATOR_KEYSTORE` = base64 of the
  signing keystore (alias `alias`, password `ReVanced`); `PAGEBALL_PASS` = the password of
  the release zips (a build without it fails at the release step).
- **Push release pages** (`push-release-pages.yml`): takes the newest release of each app
  (by time, not by version): the builds in `builds.json` except those with `"page": false`
  (plain youtube, whose apk has the same name as youtube-black's), and microg. Each apk gets
  its release's timestamp after its name, e.g. `morphe-spotify-9.2.8.2987-2026-12-15_124029.apk`
  from `2026-12-15_124029-spotify`. It publishes the pageball to `RV_APPS_REPO_PATH` as before.
  The run's summary shows the total uncompressed size of the pageball's content.
  It then waits for that repo's Publish Pages run and shows its result (per job, with the
  failed steps) in the run's summary, failing if the publish failed. `RV_APPS_REPO_TOKEN`
  needs "Contents: write" and, for the result, "Actions: read" on that repo.
- **Push release** (`push-release.yml`): publishes the apks of the last CI run's artifacts.
- **Supported versions** (`versions.yml`): run it to see, in the run's summary, the
  versions the latest patches support for each app and which uploaded stock apk a
  build would use (or which one to upload), and the latest patched release of each of
  its builds (from `builds.json`). Optional input: one app.
- **Get latest patches release version** (`check.yml`): records the latest bundle
  versions in `release-versions/patches-latest.md`.

When the bundle moves to a new app version, upload the stock apk
(`YouTube-<version>.apk`, `YouTube-Music-<version>.apk`, `Google-Photos-<version>.apk`,
`mygate-<version>.apk`, `Spotify-<version>.apk`, `Truecaller-<version>.apk`,
`ProtonVPN-<version>.apk`, `WisprFlow-<version>.apk`, or `.apkm`) to the
release tagged `stock-youtube`, `stock-youtube-music`, `stock-google-photos`, `stock-mygate`,
`stock-spotify`, `stock-truecaller`, `stock-protonvpn` or `stock-wisprflow`. `patch.sh` stops if
the apk is a different app than expected. The CI log lists the supported versions when none is uploaded.

### Build releases

Every CI build creates a release in this repo:

- tag `<YYYY-MM-DD_HHMMSS>-<name>` (one timestamp per CI run), e.g. `2026-12-15_101500-youtube-black`;
- title `<name>-<version>`, e.g. `youtube-black-21.35.448`, `microg-6.0.1`;
- one file, `<md5>.zip`: the md5 of `PAGEBALL_PASS` followed by the apk file name. The zip
  is AES-256 encrypted with `PAGEBALL_PASS`, and the apk inside is named by its file name
  encrypted with the same password, so neither the zip nor its listing shows the apk.

`release-zip.sh` makes and opens these zips (needs `7z` and `openssl`):

```sh
PAGEBALL_PASS=... ./release-zip.sh unpack 0d30….zip      # -> morphe-yt-music-9.35.54.apk
PAGEBALL_PASS=... ./release-zip.sh pack morphe-yt-music-9.35.54.apk
```

7-Zip, Keka or The Unarchiver also open the zip with the password (`unzip` cannot: AES), but
then the apk keeps its encrypted name; rename it to `.apk`.

### Fetching missing stock apks (apkget, F-Droid)

Without `apk_version`, `patch.sh` patches the newest version the bundle supports:

1. that version, if it is uploaded to the app's release;
2. else that version fetched with [apkget](https://github.com/SubhashBose/apkget) (a fork of igolaizola/apkget with an Uptodown fix) from
   unofficial mirrors (APKPure, APKCombo, Uptodown, APKMirror, …), or, for the apps marked
   `fdroid` in the `APPS` table (protonvpn), from f-droid.org, which keeps about the latest
   three versions;
3. else it stops: upload that version. It does not fall back to an older uploaded version,
   so a build (and the daily scheduled run) never re-releases a version already patched.
   With `force=1` it does: the newest uploaded version the bundle supports, else the newest
   uploaded apk.

A requested `apk_version` that is not uploaded is fetched the same way.
It uses the download only if it is signed by the app's publisher: the certificate SHA-256 in
`PUBLISHER_CERTS` in `patch.sh` (read it from a stock apk with `python3 apk-cert.py <file>`),
so a modified apk is rejected. Apps without a certificate there (reddit) are never fetched.
A mirror that serves another version than asked for stops the build.

apkget is used from `PATH`, or else the latest `SubhashBose/apkget` release is downloaded
(`APKGET_REPO` in `patch.sh`) and its zip checked against the release's checksums file. It needs `python3` and `unzip`. The mirrors often block servers such as GitHub
Actions, so a fetch can fail: uploading the stock apk stays the reliable way. `apkget=0`
turns fetching off, from F-Droid too (only uploaded apks are used).

## Credits

Patch bundles: [MorpheApp/morphe-patches](https://github.com/MorpheApp/morphe-patches),
[RookieEnough/De-Vanced](https://github.com/RookieEnough/De-Vanced) (Google Photos),
[bufferk/morphe-patches](https://github.com/bufferk/morphe-patches) (MyGate, Truecaller),
[hxreborn/morphe-patches](https://github.com/hxreborn/morphe-patches) (Proton VPN),
[XBadFellaX/BadFella-Patches](https://github.com/XBadFellaX/BadFella-Patches) (Wispr Flow) and
**KazeXor Patches — k4z3x0r (https://github.com/k4z3x0r/kazexor-patches)** (Spotify).
