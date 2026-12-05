//
//  PlayingTrackFunctionsMenuDelegate.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

/*
    View controller for the functions toolbar that is displayed whenever a track is currently playing.
    Handles functions relevant to the playing track, such as favoriting, bookmarking, viewing detailed info, etc.
 
    Also handles such requests from app menus.
 */
class PlayingTrackFunctionsMenuDelegate: NSObject, NSMenuDelegate, Destroyable {
    
    // Button to add/remove the currently playing track to/from the Favorites list
    
    @IBOutlet weak var playerView: NSView!
    
    
    // Popup view that displays a brief notification when the currently playing track is added/removed to/from the Favorites list
    private lazy var infoPopup: InfoPopupViewController = InfoPopupViewController.instance
    
    private lazy var messenger = Messenger(for: self)
    
    override func awakeFromNib() {
        
        super.awakeFromNib()
        
        
        // Subscribe to various notifications
        
        messenger.subscribe(to: .Favorites.itemAdded, handler: trackAddedToFavorites(_:))
        messenger.subscribe(to: .Favorites.itemsRemoved, handler: tracksRemovedFromFavorites(_:))
        
        messenger.subscribe(to: .Favorites.addOrRemove, handler: addOrRemoveFavorite)
        
    }
    
    func destroy() {
        
        TrackInfoWindowController.destroy()
        messenger.unsubscribeFromAll()
    }
    
    // Shows a popover with detailed information for the currently playing track, if there is one
    @IBAction func moreInfoAction(_ sender: AnyObject) {
        messenger.publish(.Player.trackInfo)
    }
    
    // Shows (selects) the currently playing track, within the playlist, if there is one
    @IBAction func showPlayingTrackAction(_ sender: Any) {
        messenger.publish(.PlayQueue.showPlayingTrack)
    }
    
    // Adds/removes the currently playing track to/from the "Favorites" list
    @IBAction func favoriteAction(_ sender: Any) {
        addOrRemoveFavorite()
    }
    
    private func addOrRemoveFavorite() {
        
        guard let playingTrack = player.playingTrack else {return}

        // Toggle the button state
        if favorites.favoriteExists(track: playingTrack) {
            favorites.removeFavorite(track: playingTrack)
            
        } else {
            favorites.addFavorite(track: playingTrack)
        }
    }
    
    // MARK: Notif handling
    
    func trackAddedToFavorites(_ favorite: Favorite) {
        
        if let favTrack = favorite as? FavoriteTrack {
            favoritesUpdated([favTrack.track.file], true)
        }
    }
    
    func tracksRemovedFromFavorites(_ removedFavorites: Set<Favorite>) {
        favoritesUpdated(Set(removedFavorites.compactMap {($0 as? FavoriteTrack)?.track.file}), false)
    }
    
    // Responds to a notification that a track has been added to / removed from the Favorites list, by updating the UI to reflect the new state
    private func favoritesUpdated(_ updatedFavoritesFiles: Set<URL>, _ added: Bool) {
        
        // Do this only if the track in the message is the playing track
        guard let playingTrack = player.playingTrack,
                updatedFavoritesFiles.contains(playingTrack.file) else {return}
        
        // TODO: Is this really required ???
        appModeManager.mainWindow?.makeKeyAndOrderFront(self)
        
        
        infoPopup.showMessage(added ? "Track added to Favorites !" : "Track removed from Favorites !",
                                  playerView, .maxX)
    }
    

}
