#!/usr/bin/env bash
#---------------------------------------------------------------#
#  morphe-builder: patch apps with Morphe CLI + Morphe patches  #
#---------------------------------------------------------------#
#  deps: bash, curl, jq, java (21+); javac for default settings #
#---------------------------------------------------------------#
#
# Settings (all optional, pass as environment variables):
#
#   what_to_patch     youtube (default) | youtube-music | google-photos | reddit | mygate | spotify | truecaller | protonvpn | wisprflow | custom
#                     (the apps are in APPS below)
#   apk_version       stock app version to patch. Default: the newest version the patches
#                     support, from the stock APK release, else fetched with apkget (or
#                     from F-Droid, for the apps marked fdroid in APPS); if neither has it, it stops (force=1: patches an older uploaded APK).
#   apk_filename      local stock APK (.apk/.apkm/.xapk/.apks). Required for "custom";
#                     for other apps it skips the download and the version lookup.
#   apk_repo          GitHub repo whose releases hold the stock APKs, one release per app,
#                     tagged stock-<app> (stock-youtube, stock-youtube-music, ...).
#                     Default: $GITHUB_REPOSITORY or SubhashBose/morphe-builder
#   patches_repo      GitHub repo with the .mpp patches bundle, or a local .mpp file.
#                     Default: MorpheApp/morphe-patches (RookieEnough/De-Vanced for google-photos)
#   patches_tag       release tag of patches_repo to use. Default: latest release
#   cli_tag           release tag of MorpheApp/morphe-desktop to use. Default: latest release
#   force             1 = patch even if the patches do not support the version: the given
#                     apk_version or local apk_filename. Without apk_version, when the newest
#                     supported version is neither uploaded nor fetched: the newest uploaded
#                     supported version, else the newest uploaded apk
#   output_name       the <name> in the output file name morphe-<name>-<version>.apk
#                     Default: what_to_patch
#   output_apk        output file name. Default: morphe-<output_name>-<version>.apk
#   additional_args   extra Morphe CLI "patch" arguments, e.g.
#                     "-d 'Hide ads' -e 'Custom branding' -OcustomName='My app'"
#   defaults_file     in-app setting defaults (key = value per line), applied by the
#                     "Default settings" patch in custom-patches/ (needs a JDK to build it).
#                     Default: default-settings/<what_to_patch>.txt next to this script, if
#                     it exists. "none" turns it off.
#   app_name          launcher name, set by the "Custom app name" patch in custom-patches/
#                     (for apps whose bundle has no "Custom branding" patch, e.g. google-photos)
#   apkget            auto (default) | 0. auto: when the newest supported version (or the given
#                     apk_version) is not uploaded to the stock APK release, fetch it from
#                     unofficial mirrors with apkget (github.com/SubhashBose/apkget) and use it
#                     only if it is signed by the app's publisher (PUBLISHER_CERTS below).
#                     Needs python3 and unzip. Apps marked fdroid in APPS are fetched from
#                     f-droid.org instead, with the same check. 0: only use uploaded APKs.
#   apkget_proxy      HTTP or SOCKS proxy URL for apkget (its -proxy flag), e.g.
#                     socks5://user:pass@host:1080. CI sets it from the PROXY_ADDRESS secret.
#   GITHUB_TOKEN      optional, avoids GitHub API rate limits
#   MORPHE_DATA_DIR   Morphe data folder (keystore, temp files). Default: ./morphe-data
#
# List the app versions the patches support instead of patching:
#
#   ./patch.sh --list-versions
#
# lists every app in APPS (or only what_to_patch, if set) with its supported versions,
# the stock APK a build would use and the latest patched release of each of its CI builds
# (builds.json; releases of $GITHUB_REPOSITORY, default SubhashBose/morphe-builder).
# With GITHUB_STEP_SUMMARY set (GitHub Actions), it also writes a table to the job summary.
#
#   ./patch.sh --outdated-builds
#
# prints the builds in builds.json whose app's newest supported version (or the build's pinned
# "version") is newer than the build's latest patched release (or that have none); CI's
# only-new input builds only these.

set -eo pipefail

# Apps: name (what_to_patch; the stock APK release is tagged stock-<name>), package, stock APK file
# prefix (<prefix>-<version>.apk), default patches repo, and where a stock APK that is not
# uploaded is fetched from: "fdroid" = f-droid.org, nothing = the mirrors, with apkget.
# A new row is patched and listed.
APPS="
youtube        com.google.android.youtube             YouTube        MorpheApp/morphe-patches
youtube-music  com.google.android.apps.youtube.music  YouTube-Music  MorpheApp/morphe-patches
google-photos  com.google.android.apps.photos         Google-Photos  RookieEnough/De-Vanced
reddit         com.reddit.frontpage                   Reddit         MorpheApp/morphe-patches
mygate         com.mygate.user                        mygate         bufferk/morphe-patches
spotify        com.spotify.music                      Spotify        k4z3x0r/kazexor-patches
truecaller     com.truecaller                         Truecaller     bufferk/morphe-patches
protonvpn      ch.protonvpn.android.reproducible      ProtonVPN      hxreborn/morphe-patches   fdroid
wisprflow      com.wispr.flowapp                      WisprFlow      XBadFellaX/BadFella-Patches
"

# SHA-256 of each app's publisher signing certificate. An APK fetched with apkget from an
# unofficial mirror (or from F-Droid) is used only if it is signed with it, so a modified APK
# is rejected.
# An app without a line here is never fetched (only uploaded APKs are used).
# Read it from a stock APK with: python3 apk-cert.py <apk or apks/xapk/apkm>
PUBLISHER_CERTS="
com.google.android.youtube             3d7a1223019aa39d9ea0e3436ab7c0896bfb4fb679f4de5fe7c23f326c8f994a
com.google.android.apps.youtube.music  a2a1ad7ba7f41dfca4514e2afeb90691719af6d0fdbed4b09bbf0ed897701ceb
com.google.android.apps.photos         3d7a1223019aa39d9ea0e3436ab7c0896bfb4fb679f4de5fe7c23f326c8f994a
com.mygate.user                        50639f303e2376ba70ed5445f97fa08221e9abbe1ee2bde56ea58d953ac2d3c6
com.spotify.music                      6505b181933344f93893d586e399b94616183f04349cb572a9e81a3335e28ffd
com.truecaller                         7712b5f255f2c85b8b164519116ac4381bb9a3582dcdd2b73ac06ee7464913ae
ch.protonvpn.android.reproducible      dcc9439ec1a6c6a8d0203f3423ee42bcc8b970628e53cb73a0393f398dd5b853
com.wispr.flowapp                      0f0f93d294c479ccd0ddce1bad232af5640c1faaa468612869c2208d7714c432
"

# repo whose latest release provides apkget when it is not installed
APKGET_REPO=SubhashBose/apkget

RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

out() { printf '%b\n' "$*"; }
die() { out "${RED}$*${NC}" >&2; exit 1; }

need() { command -v "$1" >/dev/null || die "$1 is required, exiting!"; }

gh_api() {
    curl -fsSL --retry 3 \
        -H 'Accept: application/vnd.github+json' \
        ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/$1"
}

download() { # <url> <file>
    out "${BLUE}downloading $2${NC}"
    local progress=-sS
    [ -t 2 ] && progress=--progress-bar
    curl -fL --retry 3 "$progress" -o "$2.part" "$1" && mv "$2.part" "$2"
}

# Morphe silently ignores unknown patch names in -e/-d, so check them here:
# a renamed patch would otherwise quietly stay enabled (or disabled).
check_patch_names() {
    local names arg next="" bad=()
    names=$(morphe list-patches --patches "$patches_file" ${package:+-f "$package"} 2>&1 |
        sed -n 's/^Name: //p')
    for arg in "${extra_args[@]}"; do
        if [ -n "$next" ]; then
            next=""
            grep -qxF -- "$arg" <<<"$names" || bad+=("$arg")
            continue
        fi
        case "$arg" in
            -e | -d | --enable | --disable) next=1 ;;
            --enable=* | --disable=*) grep -qxF -- "${arg#*=}" <<<"$names" || bad+=("${arg#*=}") ;;
        esac
    done
    if [ "${#bad[@]}" -gt 0 ]; then
        out "${RED}these patches are not in $patches_repo $patches_tag:${NC}"
        printf '  %s\n' "${bad[@]}" >&2
        die "fix the -e/-d names in additional_args (see: java -jar $cli_file list-patches --patches $patches_file -f $package), exiting!"
    fi
}

# release_asset <repo> <tag|""> <jq regex>  ->  prints "<tag> <asset name> <download url>"
release_asset() {
    local path="releases/latest"
    [ -n "$2" ] && path="releases/tags/$2"
    gh_api "repos/$1/$path" | jq -r --arg re "$3" \
        '. as $r | [.assets[] | select(.name | test($re))][0] | select(. != null) | "\($r.tag_name) \(.name) \(.browser_download_url)"'
}

morphe() { java -jar "$cli_file" "$@"; }

app_names() { awk 'NF { print $1 }' <<<"$APPS"; }

# app_info <app>: sets package, apk_prefix, app_patches_repo, app_cert and fetch_from (what
# fetch_apk uses: apkget or F-Droid); fails for an unknown app
app_info() {
    local source
    read -r _ package apk_prefix app_patches_repo source < <(awk -v a="$1" '$1 == a' <<<"$APPS") &&
        [ -n "$package" ] || return 1
    app_cert=$(awk -v p="$package" '$1 == p { print $2 }' <<<"$PUBLISHER_CERTS")
    fetch_from=apkget
    [ "$source" != fdroid ] || fetch_from=F-Droid
}

# whether a missing stock APK of this app may be fetched ($fetch_from)
can_fetch() { [ "${apkget:-auto}" != 0 ] && [ -n "$app_cert" ]; }

setup() {
    : "${apk_repo:=${GITHUB_REPOSITORY:-SubhashBose/morphe-builder}}"
    : "${force:=0}"
    : "${MORPHE_DATA_DIR:=$PWD/morphe-data}"
    export MORPHE_DATA_DIR

    need curl
    need jq
    need java
    java_major=$(java -version 2>&1 | awk -F'"' '/version/ {split($2, v, "."); print (v[1] == 1 ? v[2] : v[1]); exit}')
    [ "${java_major:-0}" -ge 21 ] || die "java 21 or newer is required, found ${java_major:-none}, exiting!"
    out "${YELLOW}java version $java_major found${NC}"

    ## Morphe CLI
    read -r cli_tag cli_name cli_url < <(release_asset MorpheApp/morphe-desktop "$cli_tag" '-all\.jar$') ||
        die "getting Morphe CLI release info failed, exiting!"
    [ -n "$cli_url" ] || die "no Morphe CLI jar found in MorpheApp/morphe-desktop ${cli_tag:-latest}, exiting!"
    cli_file=$cli_name
    [ -f "$cli_file" ] || download "$cli_url" "$cli_file"
    out "${YELLOW}morphe cli     : $cli_tag ($cli_file)${NC}"
}

# get_patches <repo or local .mpp> <tag|"">: sets bundle_file, bundle_tag (downloads if needed)
get_patches() {
    local name url
    if [ -f "$1" ]; then
        bundle_file=$1
        bundle_tag=local
        return
    fi
    read -r bundle_tag name url < <(release_asset "$1" "$2" '\.mpp$') ||
        die "getting patches release info from $1 failed, exiting!"
    [ -n "$url" ] || die "no .mpp file found in $1 ${2:-latest}, exiting!"
    bundle_file="${1//\//_}-${bundle_tag}.mpp"
    [ -f "$bundle_file" ] || download "$url" "$bundle_file"
}

# supported_versions <bundle> <package>: "<version> <number of patches>" lines, newest first.
# Morphe prints "\t<version> [versionCodes: ...] (<n> patches)", the versionCodes part only
# for some bundles.
supported_versions() {
    morphe list-versions --patches "$1" -f "$2" 2>&1 |
        awk '/^\t[0-9]/ { n = $0; sub(/.*\(/, "", n); sub(/ patch.*/, "", n); print $1, n }' |
        sort -k1,1Vr
}

# stock_assets <app>: "<name> <url>" of the stock APKs in the $apk_repo release tagged stock-<app>
stock_assets() {
    gh_api "repos/$apk_repo/releases/tags/stock-$1" | jq -r '.assets[] | "\(.name) \(.browser_download_url)"'
}

asset_for() { # <version> -> "<name> <url>" from $assets, for $apk_prefix
    awk -v p="$apk_prefix-$1." '
        index($1, p) == 1 && $1 ~ /\.(apk|apkm|xapk|apks)$/ { print; exit }' <<<"$assets"
}

uploaded_versions() { # from $assets, for $apk_prefix, oldest first
    awk -v p="$apk_prefix-" 'index($1, p) == 1 && $1 ~ /\.(apk|apkm|xapk|apks)$/ {
        n = substr($1, length(p) + 1); sub(/\.[a-z]+$/, "", n); print n }' <<<"$assets" | sort -uV
}

# ensure_apkget: sets apkget_bin, from PATH or the latest $APKGET_REPO release; its zip must
# match the release's checksums file (catches broken downloads)
ensure_apkget() {
    local os arch platform rel tag url sums_url zip dir want got
    [ -n "$apkget_bin" ] && return
    if command -v apkget >/dev/null; then
        apkget_bin=$(command -v apkget)
        return
    fi
    case "$(uname -s)" in Linux) os=linux ;; Darwin) os=macos ;; *) return 1 ;; esac
    case "$(uname -m)" in x86_64 | amd64) arch=amd64 ;; aarch64 | arm64) arch=arm64 ;; *) return 1 ;; esac
    platform=${os}_$arch
    rel=$(gh_api "repos/$APKGET_REPO/releases/latest") ||
        { out "${RED}getting the latest $APKGET_REPO release failed${NC}"; return 1; }
    tag=$(jq -r '.tag_name' <<<"$rel")
    url=$(jq -r --arg z "_$platform.zip" \
        '[.assets[] | select(.name | endswith($z))][0].browser_download_url // empty' <<<"$rel")
    sums_url=$(jq -r \
        '[.assets[] | select(.name | endswith("_checksums.txt"))][0].browser_download_url // empty' <<<"$rel")
    if [ -z "$url" ] || [ -z "$sums_url" ]; then
        out "${RED}$APKGET_REPO $tag has no $platform zip or no checksums file${NC}"
        return 1
    fi
    zip=${url##*/}
    dir=apkget-${tag#v}
    out "${YELLOW}apkget         : $APKGET_REPO $tag${NC}"
    # unpacked only after its checksum matched, so a folder from an earlier run is good
    if [ -x "$dir/apkget" ]; then
        apkget_bin=$PWD/$dir/apkget
        return
    fi
    [ -f "$zip" ] || download "$url" "$zip" || return 1
    want=$(curl -fsSL --retry 3 "$sums_url" | awk -v z="$zip" '$2 == z { print $1 }')
    got=$( (sha256sum "$zip" 2>/dev/null || shasum -a 256 "$zip") | awk '{ print $1 }')
    if [ -z "$want" ] || [ "$got" != "$want" ]; then
        out "${RED}$zip has SHA-256 $got, the release's checksums file says '${want:-nothing}': not using it${NC}"
        rm -f "$zip"
        return 1
    fi
    rm -rf "$dir.part" "$dir"
    unzip -oq "$zip" apkget -d "$dir.part" && chmod +x "$dir.part/apkget" && mv "$dir.part" "$dir" || return 1
    apkget_bin=$PWD/$dir/apkget
}

# apkget_apk <version> <dir>: downloads $package <version> with apkget from unofficial mirrors
# to <dir>, sets path
apkget_apk() {
    command -v unzip >/dev/null || command -v apkget >/dev/null ||
        { out "${RED}apkget fallback needs unzip${NC}"; return 1; }
    ensure_apkget || { out "${RED}apkget is not available for this system${NC}"; return 1; }
    out "${BLUE}fetching $package $1 with apkget (unofficial mirrors)${apkget_proxy:+ through the proxy}${NC}"
    path=$("$apkget_bin" ${apkget_proxy:+-proxy "$apkget_proxy"} -output "$2" -version "$1" "$package" | tail -n1)
}

# fdroid_apk <version> <dir>: downloads $package <version> from f-droid.org to <dir>, sets path.
# The apks are named by version code, which its API gives for the versions it still has (about
# the latest three).
fdroid_apk() {
    local json code
    out "${BLUE}fetching $package $1 from F-Droid${NC}"
    json=$(curl -fsSL --retry 3 "https://f-droid.org/api/v1/packages/$package") || return 1
    code=$(jq -r --arg v "$1" '[.packages[] | select(.versionName == $v) | .versionCode] | max // empty' <<<"$json") || return 1
    if [ -z "$code" ]; then
        out "${RED}F-Droid has $package $(jq -r '[.packages[].versionName] | join(", ")' <<<"$json"), not $1${NC}"
        return 1
    fi
    path=$2/${package}_$code.apk
    download "https://f-droid.org/repo/${path##*/}" "$path"
}

# fetch_apk <version>: downloads $package <version> from $fetch_from (apkget or F-Droid) and
# keeps it as $apk_prefix-<version>.<ext> only if the publisher signed it (sets apk_filename)
fetch_apk() {
    local v=$1 dir path="" cert get=apkget_apk
    [ "$fetch_from" != F-Droid ] || get=fdroid_apk
    command -v python3 >/dev/null || { out "${RED}fetching a stock apk needs python3${NC}"; return 1; }
    dir=$(mktemp -d)
    if ! "$get" "$v" "$dir" || [ ! -f "$path" ]; then
        out "${RED}$fetch_from could not fetch $package $v${NC}"
        rm -rf "$dir"
        return 1
    fi
    if ! cert=$(python3 "$script_dir/apk-cert.py" "$path"); then
        out "${RED}$(basename "$path") from $fetch_from has no APK signature: rejected${NC}"
        rm -rf "$dir"
        return 1
    fi
    if [ "$cert" != "$app_cert" ]; then
        out "${RED}$(basename "$path") from $fetch_from is signed with $cert, not the publisher's $app_cert: rejected${NC}"
        rm -rf "$dir"
        return 1
    fi
    apk_filename=$apk_prefix-$v.${path##*.}
    mv "$path" "$apk_filename"
    rm -rf "$dir"
    out "${YELLOW}fetched        : $apk_filename (signed by the publisher)${NC}"
}

# patched_releases: "<build> <version> <url>" of the newest patched release of each build
# (CI tags them <YYYY-MM-DD_HHMMSS>-<build>, titled <build>-<version>), by publish time
patched_releases() {
    local page=1 json all="[]"
    while :; do
        json=$(gh_api "repos/$release_repo/releases?per_page=100&page=$page") || return 1
        all=$(jq -ce --argjson a "$all" 'if type == "array" then $a + . else error end' <<<"$json") || return 1
        [ "$(jq length <<<"$json")" -eq 100 ] || break
        page=$((page + 1))
    done
    jq -r '[.[] | select((.draft | not) and (.tag_name | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}-.")))
            | .build = .tag_name[18:]]
        | group_by(.build) | map(sort_by(.published_at, .tag_name) | last) | .[]
        | .build as $b | "\($b) \((.name // "") | ltrimstr($b + "-") | if . == "" then "?" else . end) \(.html_url)"' <<<"$all"
}

# load_patched [strict]: sets release_repo and patched (patched_releases' lines); if the
# releases cannot be listed, patched is "?", or with strict it dies
load_patched() {
    release_repo=${GITHUB_REPOSITORY:-SubhashBose/morphe-builder}
    patched=$(patched_releases) && return
    [ -z "$1" ] || die "listing the releases of $release_repo failed, exiting!"
    patched="?"
}

# builds_of <app>: the names of the builds of <app> in builds.json (none if it has no file)
builds_of() {
    jq -r --arg a "$1" '.[] | select(.app == $a) | .name' "$script_dir/builds.json" 2>/dev/null || true
}

# app_patches <app>: app_info, then the app's patches bundle (get_patches)
app_patches() {
    app_info "$1" || die "'$1' is not in APPS, exiting!"
    get_patches "${patches_repo:-$app_patches_repo}" "$patches_tag"
}

# newer <a> <b>: whether version a is newer than version b
newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" = "$1" ]; }

# build_status <build> <newest supported version or "">: sets pver and purl (the build's latest
# patched release, empty if none) and outdated (yes/no) and why: a build is outdated, so
# CI's only-new builds it, if the newest supported version is newer than its release, if it
# has no release or if its app's patches name no versions
build_status() {
    pver="" purl=""
    [ "$patched" = "?" ] || read -r _ pver purl < <(awk -v b="$1" '$1 == b' <<<"$patched") || true
    outdated=yes
    if [ -z "$2" ]; then
        why="the patches name no versions"
    elif [ -z "$pver" ] || [ "$pver" = "?" ]; then
        why="no patched release"
    elif newer "$2" "$pver"; then
        why="newer version"
    else
        outdated=no
        why="up to date"
    fi
}

# build_pin <build>: the stock version builds.json pins the build to ("version"), if any
build_pin() {
    jq -r --arg b "$1" '.[] | select(.name == $b) | .version // empty' "$script_dir/builds.json" 2>/dev/null || true
}

# build_check <build> <newest supported version or ""> <supported versions, one per line>:
# build_status against the version the build patches: its pin (build_pin), else the newest
# supported one; also sets pin. A pin the patches no longer support is never outdated: CI's
# only-new leaves the build out (built anyway, it would stop unless forced).
build_check() {
    pin=$(build_pin "$1")
    build_status "$1" "${pin:-$2}"
    if [ -n "$pin" ] && [ -n "$3" ] && ! grep -qxF "$pin" <<<"$3"; then
        outdated=no
        why="pinned $pin is not supported by the patches"
    fi
}

list_versions() {
    local apps app summary="" line v n use top list sup builds b md txt patched_md patched_txt
    setup
    apps=${what_to_patch:-$(app_names)}
    load_patched
    summary="| App | Patches | Supported versions (newest first, number of patches) | Stock APK a build uses | Latest patched |"$'\n'
    summary+="|---|---|---|---|---|"$'\n'
    for app in $apps; do
        app_patches "$app"
        list=""
        sup=""
        use=""
        top=""
        assets=$(stock_assets "$app" 2>/dev/null) || assets=""
        out "${YELLOW}$app ($package), $([ -f "${patches_repo:-$app_patches_repo}" ] || echo "${patches_repo:-$app_patches_repo} ")$bundle_tag:${NC}"
        while read -r v n; do
            [ -n "$v" ] || continue
            list+="${list:+, }$v ($n)"
            sup+="$v"$'\n'
            [ -n "$top" ] || top=$v
            if [ -z "$use" ] && [ -n "$(asset_for "$v")" ]; then use=$v; fi
            out "    $v  ($n patches)$([ -n "$(asset_for "$v")" ] && echo "  uploaded")"
        done < <(supported_versions "$bundle_file" "$package")
        [ -n "$list" ] || { list="none"; out "    no supported versions"; }
        if [ "$list" = none ]; then
            line="-"
        elif [ "$use" = "$top" ]; then
            line="$use"
        elif can_fetch; then
            line="$top fetched with $fetch_from, else it stops (upload \`$apk_prefix-$top.apk\`)"
        elif [ -z "$assets" ]; then
            line="none: no \`stock-$app\` release in $apk_repo"
        else
            line="none: upload \`$apk_prefix-$top.apk\`"
        fi
        out "    build uses: ${line//\`/}"
        # latest patched release of each build, prefixed by the build name when there are several
        builds=$(builds_of "$app")
        patched_md=""
        patched_txt=""
        if [ -z "$builds" ]; then
            patched_md="-"; patched_txt="not built by CI"
        elif [ "$patched" = "?" ]; then
            patched_md="?"; patched_txt="? (could not list the releases of $release_repo)"
        else
            for b in $builds; do
                build_check "$b" "$top" "$sup"
                [ "$(wc -w <<<"$builds")" -gt 1 ] && { md="$b "; txt="$b "; } || { md=""; txt=""; }
                if [ -n "$pver" ]; then md+="[$pver]($purl)"; txt+="$pver"; else md+="none"; txt+="none"; fi
                [ -z "$pin" ] || { md+=" (pinned $pin)"; txt+=" (pinned $pin)"; }
                case $why in
                    "newer version") md+=" (outdated)"; txt+=" (outdated)" ;;
                    pinned*) md+=" (pin not supported)"; txt+=" (pin not supported)" ;;
                esac
                patched_md+="${patched_md:+<br>}$md"
                patched_txt+="${patched_txt:+, }$txt"
            done
        fi
        out "    latest patched: $patched_txt"
        summary+="| $app | $([ -f "${patches_repo:-$app_patches_repo}" ] && echo "$bundle_file" || echo "${patches_repo:-$app_patches_repo} $bundle_tag") | $list | $line | $patched_md |"$'\n'
    done
    if [ -n "$GITHUB_STEP_SUMMARY" ]; then
        { echo "## Supported app versions"; echo
          echo "Morphe CLI $cli_tag, stock APKs from \`$apk_repo\`, patched releases from \`$release_repo\`."; echo
          printf '%s' "$summary"; } >> "$GITHUB_STEP_SUMMARY"
    fi
}

# outdated_builds: prints (one per line) the builds in builds.json that are outdated (see
# build_check). Logs go to stderr; with GITHUB_STEP_SUMMARY set, the comparison is also
# written to the job summary.
outdated_builds() {
    local app b top sup summary
    exec 3>&1 1>&2
    setup
    load_patched strict
    summary="| Build | Version to patch | Latest patched | Build |"$'\n'"|---|---|---|---|"$'\n'
    for app in $(jq -r '.[].app' "$script_dir/builds.json" | awk '!seen[$0]++'); do
        app_patches "$app"
        sup=$(supported_versions "$bundle_file" "$package" | awk '{ print $1 }')
        top=$(head -n1 <<<"$sup")
        for b in $(builds_of "$app"); do
            build_check "$b" "$top" "$sup"
            out "${YELLOW}$b: $([ -n "$pin" ] && echo "pinned $pin" || echo "newest supported ${top:--}"), latest patched ${pver:--}: $why${NC}"
            summary+="| $b | $([ -n "$pin" ] && echo "$pin (pinned)" || echo "${top:--}") | ${pver:--} | $outdated ($why) |"$'\n'
            [ "$outdated" = no ] || echo "$b" >&3
        done
    done
    if [ -n "$GITHUB_STEP_SUMMARY" ]; then
        { echo "## Builds with a newer supported version"; echo
          echo "Patched releases from \`$release_repo\`."; echo
          printf '%s' "$summary"; } >> "$GITHUB_STEP_SUMMARY"
    fi
}

main() {
    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)
    if [ "$1" = --list-versions ]; then
        list_versions
        return
    fi
    if [ "$1" = --outdated-builds ]; then
        outdated_builds
        return
    fi
    [ $# -eq 0 ] || die "unknown argument '$1' (settings are environment variables, see the top of patch.sh), exiting!"

    : "${what_to_patch:=youtube}"
    if [ "$what_to_patch" = custom ]; then
        package=
    else
        app_info "$what_to_patch" || die "'$what_to_patch' is not supported, exiting!"
    fi
    : "${patches_repo:=${app_patches_repo:-MorpheApp/morphe-patches}}"
    setup

    ## patches bundle
    get_patches "$patches_repo" "$patches_tag"
    patches_file=$bundle_file
    patches_tag=$bundle_tag
    out "${YELLOW}patches        : $patches_repo $patches_tag ($patches_file)${NC}"

    ## stock apk
    if [ "$what_to_patch" = custom ] || { [ -n "$apk_filename" ] && [ -f "$apk_filename" ]; }; then
        [ -n "$apk_filename" ] || die "please set apk_filename to the apk to patch, exiting!"
        [ -f "$apk_filename" ] || die "$apk_filename does not exist, exiting!"
        [ -n "$apk_version" ] || apk_version=$(basename "$apk_filename" | grep -oE '[0-9]+(\.[0-9]+)+' | head -1)
        [ -n "$apk_version" ] || apk_version=custom
        out "${YELLOW}local apk      : $apk_filename${NC}"
        # the version of a local apk is not checked here, so force=1 is simply passed on:
        # without it Morphe skips the patches that do not support the apk's version
        if [ "$force" = 1 ]; then
            out "${RED}force=1: patching even if the patches do not support this version${NC}"
            force_args=(--force)
        fi
    else
        # versions the patches support, best first
        supported=()
        while read -r v _; do supported+=("$v"); done < <(supported_versions "$patches_file" "$package")
        [ "${#supported[@]}" -gt 0 ] || die "the patches support no version of $package, exiting!"
        out "${YELLOW}supported      : ${supported[*]}${NC}"

        # stock apks uploaded to $apk_repo, release tag = stock-$what_to_patch
        if ! assets=$(stock_assets "$what_to_patch"); then
            can_fetch || die "getting stock apks from $apk_repo release 'stock-$what_to_patch' failed, exiting!"
            out "${RED}no stock apks from $apk_repo release 'stock-$what_to_patch'${NC}"
            assets=""
        fi
        available=$(uploaded_versions)

        fetched=""
        if [ -z "$apk_version" ]; then
            # 1. the newest supported version, uploaded  2. else fetched (fetch_apk)  3. else stop;
            # only with force=1: the newest uploaded supported version, else the newest uploaded apk
            newest=${supported[0]}
            if [ -n "$(asset_for "$newest")" ]; then
                apk_version=$newest
            elif can_fetch && fetch_apk "$newest"; then
                apk_version=$newest
                fetched=1
            else
                out "${RED}$what_to_patch $newest (the newest supported version) is not uploaded to https://github.com/$apk_repo/releases/tag/stock-$what_to_patch$(can_fetch && echo " and $fetch_from could not fetch it")${NC}"
                out "${RED}  supported : ${supported[*]}${NC}"
                out "${RED}  uploaded  : $(echo $available)${NC}"
                out "${RED}upload $apk_prefix-$newest.apk (or .apkm) there, or run with force=1 to patch an older uploaded one${NC}"
                [ "$force" = 1 ] || exit 1
                for v in "${supported[@]:1}"; do
                    [ -n "$(asset_for "$v")" ] && { apk_version=$v; break; }
                done
                [ -n "$apk_version" ] || apk_version=$(tail -n1 <<<"$available")
                [ -n "$apk_version" ] || die "no $what_to_patch apk uploaded at all, exiting!"
                out "${RED}force=1: patching the uploaded $apk_version instead${NC}"
            fi
        fi

        if ! printf '%s\n' "${supported[@]}" | grep -qxF "$apk_version"; then
            [ "$force" = 1 ] || die "$what_to_patch $apk_version is not supported by $patches_repo $patches_tag (supported: ${supported[*]}); set force=1 to patch anyway, exiting!"
            out "${RED}$what_to_patch $apk_version is not supported by the patches, patching anyway (force=1)${NC}"
            force_args=(--force)
        fi

        if [ -z "$fetched" ]; then
            if read -r apk_name apk_url < <(asset_for "$apk_version"); then
                apk_filename=$apk_name
                [ -f "$apk_filename" ] || download "$apk_url" "$apk_filename"
            elif can_fetch && fetch_apk "$apk_version"; then
                fetched=1
            else
                die "$apk_prefix-$apk_version is not uploaded to $apk_repo release 'stock-$what_to_patch'$(can_fetch && echo " and $fetch_from could not fetch it"), exiting!"
            fi
        fi
    fi
    out "${YELLOW}$what_to_patch version to be patched : $apk_version${NC}"

    : "${output_apk:=morphe-${output_name:-$what_to_patch}-${apk_version}.apk}"

    # additional_args is a shell-quoted string, e.g. "-d 'Hide ads' -OcustomName='YouTube Premium'"
    eval "extra_args=($additional_args)"
    check_patch_names

    ## custom patches bundle (custom-patches/): "Default settings" and "Custom app name"
    custom_args=()
    if [ -z "$defaults_file" ] && [ -f "$script_dir/default-settings/$what_to_patch.txt" ]; then
        defaults_file=$script_dir/default-settings/$what_to_patch.txt
    fi
    [ "$defaults_file" = none ] && defaults_file=
    if [ -n "$defaults_file" ]; then
        [ -f "$defaults_file" ] || die "defaults_file $defaults_file does not exist, exiting!"
        out "${YELLOW}setting defaults : $defaults_file${NC}"
        custom_args+=(-e "Default settings"
            "-OdefaultsFile=$(cd "$(dirname "$defaults_file")" && pwd)/$(basename "$defaults_file")")
    fi
    if [ -n "$app_name" ]; then
        out "${YELLOW}app name         : $app_name${NC}"
        custom_args+=(-e "Custom app name" "-OappName=$app_name")
    fi
    if [ "${#custom_args[@]}" -gt 0 ]; then
        [ -x "$script_dir/custom-patches/build.sh" ] ||
            die "custom-patches/build.sh not found next to patch.sh, needed for defaults_file/app_name, exiting!"
        "$script_dir/custom-patches/build.sh" "$cli_file" custom-patches.mpp >/dev/null ||
            die "building custom-patches failed, exiting!"
        custom_args=(--patches custom-patches.mpp "${custom_args[@]}")
    fi

    out "${BLUE}patching started, it may take a while please be patient${NC}"
    patch_log=$(mktemp)
    # -e/-d/-O apply to the bundle given before them, so they go after its -p
    morphe patch \
        --patches "$patches_file" \
        "${force_args[@]}" \
        "${extra_args[@]}" \
        "${custom_args[@]}" \
        --out "$output_apk" \
        "$apk_filename" 2>&1 | tee "$patch_log"

    [ -f "$output_apk" ] || die "patching failed, $output_apk was not created!"
    # Morphe patches any apk, even a wrong one (with no patches), so check what it patched
    apk_package=$(sed -n 's/.*Filtering patches for \([^ ]*\) v.*/\1/p' "$patch_log" | head -1)
    patched_version=$(sed -n 's/.*Filtering patches for [^ ]* v\(.*\)\.\.\..*/\1/p' "$patch_log" | head -1)
    applied=$(sed -n 's/.*Applying \([0-9]*\) patches.*/\1/p' "$patch_log" | head -1)
    rm -f "$patch_log"
    if [ -n "$package" ] && [ -n "$apk_package" ] && [ "$apk_package" != "$package" ]; then
        rm -f "$output_apk"
        die "$apk_filename is $apk_package, not $what_to_patch ($package): upload the right apk, exiting!"
    fi
    # a mirror may serve another version than the one asked for
    if [ -n "$fetched" ] && [ -n "$patched_version" ] && [ "$patched_version" != "$apk_version" ]; then
        rm -f "$output_apk" "$apk_filename"
        die "$fetch_from fetched $patched_version instead of $apk_version, exiting!"
    fi
    if [ "$applied" = 0 ]; then
        rm -f "$output_apk"
        [ "$force" = 1 ] || out "${RED}is $apk_version a version the patches support? force=1 patches it anyway${NC}"
        die "no patch was applied to $apk_filename, exiting!"
    fi
    out "${BLUE}done: $output_apk${NC}"
}

main "$@"

# vim: set sw=4 sts=4 ft=sh:
