# Faural

Faural is a native macOS audio player based on [Aural](https://github.com/kartik-venugopal/aural-player).

## What's new in the fork

- Organize tracks in named playlists. Pin Favorites and Bookmarks to the playlist list for quick access to favorite tracks, folders, saved positions and loops.
- Search the current playlist or all playlists. Click a result to listen while searching, or double-click to open the track in its playlist.
- Switch playlists directly in Compact and Menu Bar modes. In Unified mode, open individual effects from the player header.
- Move locked modules together by dragging any module header. Window handling also includes improvements for multiple displays and Stage Manager.

## Install

Open the Faural 4.2.17 disk image and drag **Faural.app** to **Applications**. This build is for Apple Silicon and is ad-hoc signed.

## Build from source

Open `Faural.xcodeproj` in Xcode, resolve the Swift package dependencies and build the **Faural** scheme. The player stores its application data in `~/Music/Faural/`.

See the [original documentation](Documentation/) and [license](LICENSE).
