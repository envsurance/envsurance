#!/usr/bin/env bash
# apps/macos/scripts/provisioning.sh (envsurance)
# Reads and checks provisioning profiles, for scripts/sign-release.sh, scripts/take-release-profile.sh and
# scripts/install-test-copy.sh, which source it. A provisioning profile authorizes the entitlement that links
# Envsurance to envsurance.com for passkeys: a release embeds a Developer ID profile, a test copy on a
# developer's Mac a development profile that lists that Mac. A profile is not a secret: every copy of the app
# that carries one holds it whole, in Contents/embedded.provisionprofile.
#
# Written for the bash that ships with macOS (3.2). Defines functions and runs nothing; their variables are local,
# so the scripts that source it keep their own.

# provisioning_read PROFILE PLIST: writes the property list inside the signed profile into PLIST. Fails for a
# file that is not a profile.
provisioning_read() {
  security cms -D -i "$1" > "$2" 2> /dev/null || return 1
  plutil -lint -s "$2" > /dev/null 2>&1
}

# provisioning_value PLIST PATH: prints the value at PATH, keys joined with colons, as PlistBuddy reads it.
provisioning_value() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2> /dev/null
}

# provisioning_problem PLIST KIND TEAM BUNDLE_ID UDID CERT_SHA1: prints nothing and returns 0 when the profile
# read into PLIST fits; otherwise prints why it doesn't, in words for the user, and returns 1. It fits when:
#   KIND is developer-id and the profile provisions every Mac, or KIND is development and it lists UDID
#   it belongs to TEAM, for the app TEAM.BUNDLE_ID, and has not expired
#   it lets the app claim associated domains, so the app can link to envsurance.com
#   CERT_SHA1, when it is not empty, is the SHA-1 of one of the certificates the profile was made for
provisioning_problem() {
  local plist=$1 kind=$2 team=$3 bundle=$4 udid=$5 cert=$6
  local owner app_id expiry now domains want index data sha
  owner=$(plutil -extract TeamIdentifier.0 raw -o - "$plist" 2> /dev/null) || owner=
  [ "$owner" = "$team" ] || { printf 'it belongs to team %s, not %s\n' "${owner:-unknown}" "$team"; return 1; }
  app_id=$(provisioning_value "$plist" 'Entitlements:com.apple.application-identifier') || app_id=
  [ "$app_id" = "$team.$bundle" ] ||
    { printf 'it is for %s, not %s.%s\n' "${app_id:-no app}" "$team" "$bundle"; return 1; }
  expiry=$(plutil -extract ExpirationDate raw -o - "$plist" 2> /dev/null) || expiry=
  [ -n "$expiry" ] || { printf 'it has no expiry date\n'; return 1; }
  now=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
  [ "$expiry" \> "$now" ] || { printf 'it expired on %s\n' "$expiry"; return 1; }
  domains=$(provisioning_value "$plist" 'Entitlements:com.apple.developer.associated-domains') || {
    printf 'its App ID has no Associated Domains: switch them on for the App ID, then make the profile again\n'
    return 1
  }
  case "$domains" in
    '*' | *webcredentials:envsurance.com*) ;;
    *) printf 'its associated domains leave out envsurance.com\n'; return 1 ;;
  esac
  case "$kind" in
    developer-id)
      [ "$(provisioning_value "$plist" ProvisionsAllDevices)" = true ] ||
        { printf 'it is not a Developer ID profile\n'; return 1; } ;;
    development)
      plutil -extract ProvisionedDevices json -o - "$plist" 2> /dev/null | grep -q -F -e "\"$udid\"" ||
        { printf 'it does not list this Mac, %s\n' "$udid"; return 1; } ;;
    *)
      printf 'provisioning: unknown kind %s\n' "$kind"; return 1 ;;
  esac
  [ -n "$cert" ] || return 0
  want=$(printf '%s' "$cert" | tr 'a-f' 'A-F')
  index=0
  while data=$(plutil -extract "DeveloperCertificates.$index" raw -o - "$plist" 2> /dev/null); do
    sha=$(printf '%s' "$data" | base64 --decode 2> /dev/null | shasum -a 1 | awk '{ print toupper($1) }')
    [ "$sha" = "$want" ] && return 0
    index=$((index + 1))
  done
  printf 'it was made for another certificate than the identity that signs\n'
  return 1
}

# provisioning_describe PLIST: one line naming the profile and when it expires.
provisioning_describe() {
  local name expiry
  name=$(provisioning_value "$1" Name) || name='a profile without a name'
  expiry=$(plutil -extract ExpirationDate raw -o - "$1" 2> /dev/null) || expiry='an unknown date'
  printf '"%s", valid until %s\n' "$name" "$expiry"
}
