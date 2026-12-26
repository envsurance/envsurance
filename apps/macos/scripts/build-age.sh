#!/usr/bin/env bash
# apps/macos/scripts/build-age.sh (envsurance)
# Builds the age and age-keygen helpers the app carries, from age's source release, with a pinned Go.
#
#   bash scripts/build-age.sh          from anywhere; the gate runs it before the tests
#
# Each step is checked:
#   1. Go GO_VERSION for this Mac, downloaded from Google into .build/tools and checked against its SHA-256
#   2. age's source release AGE_VERSION, downloaded from its GitHub release and checked against its SHA-256.
#      It carries every dependency in vendor/, so Go runs with its network switched off from here on
#      (GOPROXY=off, GOFLAGS=-mod=vendor, GOTOOLCHAIN=local)
#   3. age's own tests, offline, when scripts/age-build.sha256 is missing: a build passes them before it is
#      recorded. With a record they don't run, because step 5 lets only the recorded bytes through, and those have
#      passed. Running them again could only measure the Mac: one of them fails when a plugin takes more than 5
#      seconds to answer, as on GitHub's Intel Macs. They run one at a time, so that nothing slows them but the Mac,
#      and each package has half an hour instead of Go's ten minutes.
#   4. age and age-keygen for Apple silicon and Intel, with cgo off and -trimpath, which makes the build
#      reproducible: the same pins give the same bytes on any Mac
#   5. those four builds against scripts/age-build.sha256, so a build that differs fails the gate. When the
#      file is missing, a build that passed step 3 writes it, to be committed; in CI a missing file fails
#   6. each pair joined into one universal binary, twice, each signed ad hoc for where it runs:
#      .build/tools/age/bin for the app, with the hardened runtime and Config/Helper.entitlements, which keep
#      a helper inside the sandbox of the app that starts it. macOS stops such a helper anywhere else.
#      .build/tools/age/terminal for the tests and Terminal, with no entitlements.
#      Both are made from the same checked builds.
# Steps 1 to 4 run again when this file or the helper entitlements change, and whenever the record is missing.
# Every run checks the four builds against the record and makes the universal binaries again from them, so
# nothing in .build/tools/age is used that this run did not make.
#
# Downloads two files the first time. Writes into .build/tools and, once, scripts/age-build.sha256. Go runs
# with its home, caches and settings inside .build/tools/age, so nothing changes outside this folder.
#
# Written for the bash that ships with macOS (3.2).

set -u
LC_ALL=C
export LC_ALL

GO_VERSION='1.27.5'
GO_SHA256_ARM64='fc3e42ad253316ca380b8c79650e5949a2070035240bcba14020400eef19d2b0'
GO_SHA256_AMD64='830cfc7aa9cac957f03908131bee2a0e0e5d5b22f1596e2b5dcdd8740e1ee597'
AGE_VERSION='1.4.0'
AGE_SOURCE_SHA256='402c8a0881b9fa797334e4d3243ea3435885f64ef313c57fcbba962b7625ff3e'

COMMANDS='age age-keygen'
ARCHES='arm64 amd64'

die() { printf 'build-age: %s\n' "$*" >&2; exit 1; }
say() { printf 'build-age: %s\n' "$*"; }

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
SELF="$ROOT/scripts/build-age.sh"
TOOLS="$ROOT/.build/tools"
AGE_DIR="$TOOLS/age"
THIN="$AGE_DIR/thin"
BIN="$AGE_DIR/bin"
TERMINAL="$AGE_DIR/terminal"
STAMP="$AGE_DIR/.built"
RECORD="$ROOT/scripts/age-build.sha256"
ENTITLEMENTS="$ROOT/Config/Helper.entitlements"
PINS="pins age $AGE_VERSION go $GO_VERSION"

[ -f "$SELF" ] || die "run it as scripts/build-age.sh, from its place in the app folder"
[ -f "$ENTITLEMENTS" ] || die "$ENTITLEMENTS is missing"
for tool in curl shasum tar lipo codesign; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is missing. It comes with macOS and Xcode's command line tools."
done

sha() { shasum -a 256 "$1" | cut -d ' ' -f 1; }

# Before anything is downloaded: a record has to be for these pins, and CI can't make one.
if [ -f "$RECORD" ]; then
  grep -q -x -F -e "$PINS" "$RECORD" ||
    die "scripts/age-build.sha256 is for other pins than this script's ($PINS). After changing the pins," \
      'delete the file and run the gate: it runs the tests of age, then records the new build.'
elif [ "${CI:-}" = true ]; then
  die 'scripts/age-build.sha256 is missing. Run the gate on a Mac, commit the file it writes, then push again.'
fi

# What steps 1 to 4 depend on: the pins and flags in this file, and the entitlements.
key=$(cat "$SELF" "$ENTITLEMENTS" | shasum -a 256 | cut -d ' ' -f 1)

download() {   # download URL FILE
  curl --fail --silent --show-error --location --retry 3 --max-time 900 \
    --proto '=https' --proto-redir '=https' --output "$2" "$1" || die "could not download $1"
}

# Go for the arch this shell runs as. A shell under Rosetta gets Go for Intel, which builds the same bytes.
go_home() {
  case "$(uname -m)" in
    arm64) arch=arm64; want=$GO_SHA256_ARM64 ;;
    x86_64) arch=amd64; want=$GO_SHA256_AMD64 ;;
    *) die "this Mac reports the architecture $(uname -m), which Go is not pinned for" ;;
  esac
  home="$TOOLS/go-$GO_VERSION-$arch"
  if [ -x "$home/go/bin/go" ] && [ "$(cat "$home/.pinned" 2>/dev/null)" = "$GO_VERSION $want" ]; then
    return 0
  fi
  say "downloading Go $GO_VERSION for $arch"
  mkdir -p "$TOOLS" || die "cannot create $TOOLS"
  archive="$TOOLS/go-$GO_VERSION-$arch.tar.gz"
  download "https://dl.google.com/go/go$GO_VERSION.darwin-$arch.tar.gz" "$archive"
  got=$(sha "$archive")
  if [ "$got" != "$want" ]; then
    rm -f "$archive"
    die "Go $GO_VERSION for $arch has the SHA-256 $got where $want was expected. Nothing was unpacked."
  fi
  rm -rf "$home"
  mkdir -p "$home" || die "cannot create $home"
  tar -xzf "$archive" -C "$home" || die "could not unpack Go"
  rm -f "$archive"
  [ -x "$home/go/bin/go" ] || die "the Go archive did not unpack to $home/go/bin/go"
  printf '%s %s\n' "$GO_VERSION" "$want" > "$home/.pinned" || die "cannot write $home/.pinned"
}

# Steps 1 to 4: Go, the source, the tests when this build is to be recorded, and the four builds.
build_thin() {
  go_home
  src="$AGE_DIR/src"
  archive="$AGE_DIR/age-v$AGE_VERSION-source.tar.gz"
  rm -rf "$src" "$THIN" "$STAMP"
  mkdir -p "$src" "$THIN" "$AGE_DIR/home" || die "cannot create the folders under $AGE_DIR"
  say "downloading the source of age $AGE_VERSION"
  release="https://github.com/FiloSottile/age/releases/download/v$AGE_VERSION"
  download "$release/age-v$AGE_VERSION-source.tar.gz" "$archive"
  got=$(sha "$archive")
  if [ "$got" != "$AGE_SOURCE_SHA256" ]; then
    rm -f "$archive"
    die "the source of age $AGE_VERSION has the SHA-256 $got where $AGE_SOURCE_SHA256 was expected." \
      'Nothing was unpacked.'
  fi
  tar -xzf "$archive" -C "$src" || die "could not unpack the source of age"
  rm -f "$archive"
  if [ ! -f "$src/age/go.mod" ] || [ ! -d "$src/age/vendor" ]; then
    die 'the source of age did not unpack with its vendor folder'
  fi
  (
    cd "$src/age" || exit 1
    GOROOT="$home/go"
    PATH="$GOROOT/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    HOME="$AGE_DIR/home"
    GOPATH="$AGE_DIR/gopath"
    GOCACHE="$AGE_DIR/gocache"
    GOENV=off
    GOTOOLCHAIN=local
    GOFLAGS=-mod=vendor
    GOPROXY=off
    GOSUMDB=off
    GOWORK=off
    CGO_ENABLED=0
    export GOROOT PATH HOME GOPATH GOCACHE GOENV GOTOOLCHAIN GOFLAGS GOPROXY GOSUMDB GOWORK CGO_ENABLED
    if [ ! -f "$RECORD" ]; then
      say "running the tests of age $AGE_VERSION with $(go version), one at a time, which takes a few minutes"
      go test -p 1 -parallel 1 -timeout 30m ./... || exit 2
    fi
    say "building age $AGE_VERSION with $(go version)"
    for arch in $ARCHES; do
      for command in $COMMANDS; do
        GOOS=darwin GOARCH=$arch go build -trimpath -buildvcs=false \
          -o "$THIN/$command-darwin-$arch" "./cmd/$command" || exit 3
      done
    done
  )
  case $? in
    0) ;;
    2) die "the tests of age $AGE_VERSION failed. Nothing was built or recorded." ;;
    *) die "building age $AGE_VERSION failed" ;;
  esac
  rm -rf "$src"
  printf '%s\n' "$key" > "$STAMP" || die "cannot write $STAMP"
}

# The four builds, one line each, as the record holds them. Fails when one is missing.
thin_hashes() {
  for arch in $ARCHES; do
    for command in $COMMANDS; do
      [ -f "$THIN/$command-darwin-$arch" ] || return 1
    done
  done
  for arch in $ARCHES; do
    for command in $COMMANDS; do
      printf '%s  %s\n' "$(sha "$THIN/$command-darwin-$arch")" "$command-darwin-$arch"
    done
  done | sort -k 2
}

built=0
if [ ! -f "$RECORD" ] || [ "$(cat "$STAMP" 2>/dev/null)" != "$key" ] || ! thin_hashes > /dev/null; then
  build_thin
  built=1
fi
hashes=$(thin_hashes) || die "the builds in $THIN are incomplete. Delete $AGE_DIR and run this again."

# Step 5: the record.
if [ -f "$RECORD" ]; then
  recorded=$(grep -E '^[0-9a-f]{64}  ' "$RECORD" | sort -k 2)
  if [ "$recorded" != "$hashes" ]; then
    printf 'build-age: this build of age differs from the one recorded in scripts/age-build.sha256.\n' >&2
    printf 'Recorded:\n%s\nBuilt here:\n%s\n' "$recorded" "$hashes" >&2
    die 'the same pins have to give the same bytes. Nothing was signed.'
  fi
  [ "$built" = 1 ] && say "the build matches scripts/age-build.sha256, recorded after age's own tests had passed"
else
  {
    printf '# apps/macos/scripts/age-build.sha256 (envsurance)\n'
    printf '# Written by scripts/build-age.sh: the SHA-256 of age and age-keygen, built from age %s\n' "$AGE_VERSION"
    printf '# with Go %s,' "$GO_VERSION"
    printf ' before signing. Every later build, on any Mac and in CI, has to give the same bytes.\n'
    printf '# Delete this file only after changing the pins in build-age.sh, so the next build records new ones.\n'
    printf '%s\n' "$PINS"
    printf '%s\n' "$hashes"
  } > "$RECORD" || die "cannot write $RECORD"
  say 'recorded the SHA-256 of this build in scripts/age-build.sha256. Commit that file with this change.'
fi

# Step 6: universal binaries, made fresh from the checked builds and signed for where they run.

# sign_for PLACE FILE COMMAND signs FILE for the app or for Terminal. The app's copies inherit its sandbox,
# and macOS stops a program with that entitlement unless a sandboxed app starts it. The copies for Terminal
# and the tests carry no entitlements.
sign_for() {
  case $1 in
    app)
      codesign --force --sign - --options runtime --entitlements "$ENTITLEMENTS" \
        --identifier "com.envsurance.app.$3" "$2"
      ;;
    terminal)
      codesign --force --sign - --identifier "com.envsurance.terminal.$3" "$2"
      ;;
    *)
      return 1
      ;;
  esac
}

# make_universal PLACE FOLDER makes age and age-keygen for Apple silicon and Intel in FOLDER, signed for PLACE.
make_universal() {
  local place=$1 folder=$2 command out said archs
  rm -rf "$folder"
  mkdir -p "$folder" || die "cannot create $folder"
  for command in $COMMANDS; do
    out="$folder/$command"
    if ! said=$(lipo -create -output "$out" "$THIN/$command-darwin-arm64" "$THIN/$command-darwin-amd64" 2>&1); then
      printf '%s\n' "$said" >&2
      die "lipo could not join the two builds of $command"
    fi
    if ! said=$(sign_for "$place" "$out" "$command" 2>&1); then
      printf '%s\n' "$said" >&2
      die "codesign could not sign $command for the $place"
    fi
    if ! said=$(codesign --verify --strict "$out" 2>&1); then
      printf '%s\n' "$said" >&2
      die "the signature of $command for the $place does not verify"
    fi
    archs=$(lipo -archs "$out")
    case " $archs " in
      *' arm64 '*) ;;
      *) die "$command lacks Apple silicon: $archs" ;;
    esac
    case " $archs " in
      *' x86_64 '*) ;;
      *) die "$command lacks Intel: $archs" ;;
    esac
  done
}

make_universal app "$BIN"
make_universal terminal "$TERMINAL"
say "age $AGE_VERSION is ready for Apple silicon and Intel: .build/tools/age/bin for the app," \
  ".build/tools/age/terminal for the tests and Terminal"
