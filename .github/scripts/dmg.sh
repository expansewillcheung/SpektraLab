#!/bin/bash
# dmg.sh BUILT.app NAME OUT.dmg -- the app under this fork's own name, with the licences, in a DMG (release-dmg.yml, and
# mac-app-one.yml, so that a release's packing has been run before the tag is made).
set -euo pipefail
built=$1; name=$2; dmg=$3
stage=$(mktemp -d "${TMPDIR:-/tmp}/dmg.XXXXXX"); trap 'rm -rf "$stage"' EXIT
app="$stage/$name.app"
ditto "$built" "$app"
# Xcode writes CFBundleName from PRODUCT_NAME over the one gen_project.py gives it, and PRODUCT_NAME stays SpektraLab (the
# executable, the build's paths). Set here, and signed again as it was: ad hoc, its entitlements and flags kept.
plutil -replace CFBundleName -string "$name" "$app/Contents/Info.plist"
codesign --force --sign - --preserve-metadata=entitlements,flags "$app"
# The fork's name in every place macOS reads one, never SpektraLab's (README, Trademark).
for key in CFBundleDisplayName CFBundleName; do
  for plist in Info.plist Resources/{en,zh-Hans,zh-Hant,ja}.lproj/InfoPlist.strings; do
    found=$(plutil -extract $key raw "$app/Contents/$plist")
    [ "$found" = "$name" ] || { echo "::error::$plist: $key is $found"; exit 1; }
  done
done
codesign --verify --deep --strict --verbose=2 "$app"
lipo -archs "$app/Contents/MacOS/SpektraLab"
ln -s /Applications "$stage/Applications"
mkdir "$stage/Licenses"; cp license/* "$stage/Licenses/"
cp vendor/libraw/LICENSE.LGPL "$stage/Licenses/LibRaw-LICENSE.LGPL"; cp vendor/libraw/COPYRIGHT "$stage/Licenses/LibRaw-COPYRIGHT"
# hdiutil says "Resource busy" now and then on a hosted Mac: three tries.
for try in 1 2 3; do
  hdiutil create -volname "$name" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg" && break
  [ $try = 3 ] && exit 1; sleep 10
done
hdiutil verify "$dmg"
