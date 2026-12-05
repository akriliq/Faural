#!/bin/sh

#
#  build-release.sh
#  Aural
#
#  Copyright © 2022 Kartik Venugopal. All rights reserved.
#
#  This software is licensed under the MIT software license.
#  See the file "LICENSE" in the project root directory for license terms.
#

#
# Builds an Faural app bundle and optionally packages it in a compressed read-only DMG disk image suitable
# for distribution as a product release.
#
# This script accepts 1 optional argument that will determine whether to build an app bundle (.app)
# or a DMG disk image (.dmg). If no argument is specified, a DMG image will be built.
#
# Usage:
#
# ./buildReleasePackage.sh          (No argument specified, will build DMG)
# ./buildReleasePackage.sh app      (Will build app bundle)
# ./buildReleasePackage.sh dmg      (Will build DMG)
#
# NOTE - Building the DMG image requires a tool called "create-dmg". This tool must be installed on the system.
# It can be installed by running "brew install create-dmg". For more info, see:
# https://github.com/create-dmg/create-dmg.
#

# Directory containing the Faural Xcode project.
export projectDir="../.."

echo "Reading build version from Faural project ..."

# Get release version from the project.
export releaseVersion=$(xcodebuild -project "$projectDir/Faural.xcodeproj" -showBuildSettings | grep MARKETING_VERSION | cut -d'=' -f2 | tr -d ' ')

# Destination directory where the app bundle / DMG image will be stored.
export releaseDir="./Faural ${releaseVersion}"

# File names.
export archive="${releaseDir}/Faural.xcarchive"
export bundle="${releaseDir}/Faural.app"
export installer="./Faural-${releaseVersion}.dmg"
export releaseNotesFile="${projectDir}/Documentation/Release Notes.md"
export licenseFile="${projectDir}/LICENSE"

function buildAppBundle {

    echo "Building Faural ${releaseVersion} app bundle ..."

    if [ -d "${bundle}" ]; then
        rm -rf "${bundle}"
    else
        mkdir -p "${releaseDir}"
    fi

    # Build an Xcode archive.
    xcodebuild -project "$projectDir/Faural.xcodeproj" -config Release -scheme Faural -destination 'platform=macOS,arch=arm64' -destination 'platform=macOS,arch=x86_64' -archivePath "${archive}" archive
    
    # Export the app bundle from the archive.
    xcodebuild -archivePath "${archive}" -exportArchive -exportPath "${releaseDir}" -exportOptionsPlist exportOptions.plist
    
    if [ -n "${FAURAL_RELEASES_DIR+x}" ]; then
        curDir=$(pwd)
        echo "Copying dSYM from $curDir, archive is: '$archive' ..."
        cd "${archive}"
        mkdir -p "$FAURAL_RELEASES_DIR/$releaseVersion"
        cp -r dSYMs "$FAURAL_RELEASES_DIR/$releaseVersion"
        cd "${curDir}"
    fi
    
    # Remove the archive (no longer required).
    rm -rf "${archive}"
}

function buildDMG {

    echo "Building Faural ${releaseVersion} DMG image ..."

    # The app bundle needs to be built first.
    buildAppBundle

    # Remove any old installer, if present.
    if [ -f "${installer}" ]; then
        rm "${installer}"
    fi

    # Invoke the "create-dmg" tool.
    create-dmg \
      --volname "Faural ${releaseVersion}" \
      --volicon "assets/appIcon.icns" \
      --background "assets/dmg-background.png" \
      --window-pos 200 120 \
      --window-size 800 450 \
      --icon-size 70 \
      --icon "Faural.app" 230 150 \
      --hide-extension "Faural.app" \
      --app-drop-link 590 150 \
      --add-file "Release Notes.md" "${releaseNotesFile}" 470 270 \
      --add-file "LICENSE.txt" "${licenseFile}" 320 270 \
      "${installer}" \
      "${releaseDir}"
      
      if [ -n "${FAURAL_RELEASES_DIR+x}" ]; then
          echo "Copying release ..."
          cp "${installer}" "$FAURAL_RELEASES_DIR/$releaseVersion" && rm -rf "${installer}"
      fi
      
    # Remove the app bundle (no longer required).
    rm -rf "${releaseDir}"
}

# Determine build type based on program argument.
if [[ $1 == "app" ]]
then
    buildAppBundle
elif [[ $1 == "dmg" || $1 == "" ]]
then
    buildDMG
else
    echo "Invalid argument supplied: '$1'. Valid argument values include 'app', 'dmg', or no value."
    exit 1
fi

open .
echo "Done"
