//
//  CompactPlayerViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit

class CompactPlayerViewController: PlayerViewController {
    
    override var nibName: NSNib.Name? {"CompactPlayer"}
    
    private var trackInfoWidthConstraint: NSLayoutConstraint?

    @IBOutlet var functionsMenuDelegate: PlayingTrackFunctionsMenuDelegate!
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        view.menu = nil
    }
    
    override func destroy() {
        
        super.destroy()
        functionsMenuDelegate.destroy()
    }
    
    override func setUpCommandHandling() {
        
        super.setUpCommandHandling()
        
        messenger.subscribe(to: .CompactPlayer.toggleTrackInfoScrolling, handler: toggleTrackInfoScrolling)
    }
    
    override var showPlaybackPosition: Bool {
        playerUIState.showPlaybackPosition
    }
    
    override func updateTrackTextView(for track: Track?, playingChapterTitle: String? = nil) {
        updateScrollingTrackTextView(for: track)
    }
    
    override func updateTrackTextViewFonts() {
        updateScrollingTrackTextViewFonts()
    }
    
    override func updateTrackTextViewColors() {
        updateScrollingTrackTextViewColors()
    }
    
    override func updateTrackTextViewFontsAndColors() {
        updateScrollingTrackTextViewFontsAndColors()
    }
    
    override func setUpTrackInfoView() {
        
        super.setUpTrackInfoView()
        setUpScrollingTrackInfoView()
    }
    
    override func showOrHidePlaybackPosition() {
        
        super.showOrHidePlaybackPosition()
        layoutScrollingTrackTextView()
    }
    
    override func setUpScrollingTrackInfoView() {
        
        layoutScrollingTrackTextView()
        scrollingTrackTextView.scrollingEnabled = compactPlayerUIState.trackInfoScrollingEnabled
    }
    
    override func layoutScrollingTrackTextView() {
        
        let showPlaybackPosition: Bool = playerUIState.showPlaybackPosition
        
        if trackInfoWidthConstraint == nil {
            let box = scrollingTextViewContainerBox!
            box.translatesAutoresizingMaskIntoConstraints = false
            lblPlaybackPosition.translatesAutoresizingMaskIntoConstraints = false
            scrollingTrackTextView.anchorToSuperview()
            let width = box.widthAnchor.constraint(equalToConstant: 200)
            trackInfoWidthConstraint = width
            NSLayoutConstraint.activate([
                box.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
                box.topAnchor.constraint(equalTo: artView.bottomAnchor, constant: 10),
                box.heightAnchor.constraint(equalToConstant: 26), width,
                lblPlaybackPosition.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
                lblPlaybackPosition.centerYAnchor.constraint(equalTo: box.centerYAnchor),
                lblPlaybackPosition.widthAnchor.constraint(equalToConstant: 70),
                lblPlaybackPosition.heightAnchor.constraint(equalToConstant: 26)
            ])
        }
        trackInfoWidthConstraint?.constant = showPlaybackPosition ? 200 : 280

        scrollingTrackTextView.update()
    }
    
    @IBAction func toggleTrackInfoScrollingAction(_ sender: NSMenuItem) {
        toggleTrackInfoScrolling()
    }
    
    private func toggleTrackInfoScrolling() {
        
        compactPlayerUIState.trackInfoScrollingEnabled = scrollingTrackTextView.scrollingEnabled
        scrollingTrackTextView.scrollingEnabled.toggle()
    }
    
    @IBAction func toggleShowSeekPositionAction(_ sender: NSMenuItem) {
        
        playerUIState.showPlaybackPosition.toggle()
        layoutScrollingTrackTextView()
    }
    
    @IBAction func changeSeekPositionDisplayTypeAction(_ sender: PlaybackPositionDisplayTypeMenuItem) {
        
        playerUIState.playbackPositionDisplayType = sender.displayType
        setPlaybackPositionDisplayType(to: playerUIState.playbackPositionDisplayType)
    }
    
    override func showTrackInfoView() {
        messenger.publish(.View.toggleTrackInfo)
        messenger.publish(.Player.trackInfo_refresh)
    }
}
