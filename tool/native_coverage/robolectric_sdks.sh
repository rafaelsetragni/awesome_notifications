#!/bin/sh
# Downloads, one at a time, the Android SDK jars the Robolectric tests run on
# into the local Maven repository, where Robolectric looks for them first.
#
# CI caches that folder and shares it with every Android job, so Maven Central
# serves these jars (100-200 MB each) only when this list changes. The CI cache
# key is this file's hash: add a jar here when a test needs a new SDK.
#
# Usage: robolectric_sdks.sh [local Maven repository]
set -e
repo="${1:-$HOME/.m2/repository}"
central="https://repo1.maven.org/maven2"
group="org/robolectric/android-all-instrumented"

# One per `@Config(sdk = [...])` level the tests use (Robolectric 4.14 / 4.16),
# plus 15 (API 35): the default of Robolectric 4.14 for tests without one.
for version in \
  7.1.0_r7-robolectric-r1-i7 \
  8.0.0_r4-robolectric-r1-i7 \
  9-robolectric-4913185-2-i7 \
  10-robolectric-5803371-i7 \
  11-robolectric-6757853-i7 \
  12.1-robolectric-8229987-i7 \
  13-robolectric-9030017-i7 \
  14-robolectric-10818077-i7 \
  15-robolectric-12650502-i7 \
  16-robolectric-13921718-i7
do
  dir="$repo/$group/$version"
  name="android-all-instrumented-$version"
  [ -f "$dir/$name.jar" ] && continue
  tmp="$(mktemp -d)"
  for file in "$name.jar" "$name.jar.sha512" "$name.pom" "$name.pom.sha512"; do
    curl -fsSL --retry 5 --retry-delay 30 --retry-all-errors \
      -o "$tmp/$file" "$central/$group/$version/$file"
  done
  for file in "$name.jar" "$name.pom"; do
    expected="$(tr -d ' \n' < "$tmp/$file.sha512")"
    actual="$(shasum -a 512 "$tmp/$file" | cut -d' ' -f1)"
    [ "$expected" = "$actual" ] || { echo "SHA-512 mismatch: $file" >&2; exit 1; }
  done
  mkdir -p "$dir"
  mv "$tmp"/* "$dir/"
  rmdir "$tmp"
  echo "downloaded $version"
done
