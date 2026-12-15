#!/usr/bin/env bash
# release-zip.sh: the password-protected zips in the per-app build releases
#
#   release-zip.sh pack <file.apk> [out dir]     creates <md5 of PAGEBALL_PASS + file name>.zip,
#                                                prints its path
#   release-zip.sh unpack <file.zip> [out dir]   extracts the apk under its original name,
#                                                prints its path
#
# The password is $PAGEBALL_PASS. The zip is AES-256 encrypted (7-Zip; open it with 7-Zip,
# Keka or The Unarchiver, not unzip). The file inside is named by its original name encrypted
# with the same password, so neither the zip's name nor its listing shows which apk it is.
# Needs 7z (or 7zz / 7za) and openssl.

set -eo pipefail

die() { echo "release-zip.sh: $*" >&2; exit 1; }

[ -n "$PAGEBALL_PASS" ] || die "PAGEBALL_PASS is not set"
sevenzip=$(command -v 7z || command -v 7zz || command -v 7za) || die "7z (7-Zip) is needed"
command -v openssl >/dev/null || die "openssl is needed"

# encrypted file names: AES-256 with a key from PAGEBALL_PASS (PBKDF2), base64 with - and _
# instead of + and / so that it is a valid file name
enc_name() {
    printf '%s' "$1" | openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -md sha256 -salt -pass env:PAGEBALL_PASS |
        openssl base64 -A | tr '+/' '-_'
}
dec_name() {
    printf '%s\n' "$1" | tr -- '-_' '+/' | openssl base64 -d -A |
        openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -md sha256 -pass env:PAGEBALL_PASS
}

# zip_name <file name>: md5 of the file name salted with the password
zip_name() {
    printf '%s%s' "$PAGEBALL_PASS" "$1" | openssl md5 | awk '{ print $NF ".zip" }'
}

pack() {
    local file=$1 outdir=${2:-.} name enc tmp zip
    [ -f "$file" ] || die "$file does not exist"
    name=$(basename "$file")
    enc=$(enc_name "$name")
    zip=$(cd "$outdir" && pwd)/$(zip_name "$name")
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    cp "$file" "$tmp/$enc"
    rm -f "$zip"
    # -mx0: store, an apk is compressed already
    (cd "$tmp" && "$sevenzip" a -tzip -mem=AES256 -mx0 -p"$PAGEBALL_PASS" "$zip" "$enc" >/dev/null) ||
        die "creating $zip failed"
    echo "$zip"
}

unpack() {
    local zip=$1 outdir=${2:-.} tmp files name
    [ -f "$zip" ] || die "$zip does not exist"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    "$sevenzip" x -o"$tmp" -p"$PAGEBALL_PASS" -y "$zip" >/dev/null || die "extracting $zip failed (wrong password?)"
    files=("$tmp"/*)
    [ "${#files[@]}" -eq 1 ] && [ -f "${files[0]}" ] || die "$zip should hold exactly one file"
    name=$(dec_name "$(basename "${files[0]}")") || die "the file name in $zip cannot be decrypted (wrong password?)"
    case "$name" in */* | .* | "") die "$zip holds a bad file name" ;; esac
    mv "${files[0]}" "$outdir/$name"
    echo "$outdir/$name"
}

case "$1" in
    pack | unpack) "$@" ;;
    *) die "usage: release-zip.sh pack <file.apk> [out dir] | unpack <file.zip> [out dir]" ;;
esac
