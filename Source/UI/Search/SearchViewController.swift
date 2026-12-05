//
//  SearchViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//

import Cocoa

class SearchViewController: NSViewController, NSSearchFieldDelegate {
    
    override var nibName: NSNib.Name? {"Search"}
    
    @IBOutlet weak var lblCaption: NSTextField!
    @IBOutlet weak var searchField: NSSearchField!
    
    @IBOutlet weak var lblSummary: NSTextField!
    @IBOutlet weak var resultsTable: CompactPlayQueueSearchResultsTableView!
    
    @IBOutlet weak var btnDone: NSButton!
    
    private let searchIcon = NSImageView()
    private let searchFieldFrame = NSView()
    private let clearSearchButton = NSButton()
    private weak var settingsButton: NSButton?
    private var scopeButtons: [NSButton] = []
    private var playlistScope: SearchPlaylistScope = .playlist
    private var searchGeneration = 0

    private var searchPlaylists: [PlayQueue] {
        let settings = preferences.playQueuePreferences
        return playlistCatalog.playlistsForSearch(in: playlistScope, includeFavorites: settings.searchInFavorites,
                                                 includeBookmarks: settings.searchInBookmarks)
    }

    var searchQuery: SearchQuery = SearchQuery()
    
    // Current search results
    private(set) var searchResults: SearchResults!
    
    private lazy var messenger = Messenger(for: self)
    
    private lazy var settingsWindowController: SearchSettingsWindowController = .init()
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        
        lblCaption.stringValue = "Search"
        installSearchControls()
        configureResultColumns()
        resultsTable.allowsEmptySelection = true
        resultsTable.selectionHighlightStyle = .none
        resultsTable.searchResultsProvider = { [weak self] in self?.searchResults }
        updateSearchFieldAppearance()

        messenger.subscribe(to: .PlayQueue.searchSettingsUpdated, handler: searchSettingsUpdated)
        colorSchemesManager.registerPropertyObserver(self, forProperties: [
            \.backgroundColor, \.activeControlColor, \.inactiveControlColor,
            \.primaryTextColor, \.secondaryTextColor
        ]) { [weak self] _ in
            self?.updateSearchFieldAppearance()
        }
        
        fontSchemesManager.registerObserver(self)
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.captionTextColor, changeReceiver: lblCaption)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceiver: btnDone)
        
        // Offset the caption label a bit to the right.
        if appModeManager.currentMode == .modular,
            let lblCaptionLeadingConstraint = lblCaption.superview?.constraints.first(where: {$0.firstAttribute == .leading}) {
            
            lblCaptionLeadingConstraint.constant = 23
        }
    }

    private func installSearchControls() {
        guard let fieldContainer = searchField.superview,
              let leadingSpacing = fieldContainer.constraints.first(where: {
                  $0.firstItem === searchField && $0.firstAttribute == .leading && $0.secondItem === fieldContainer
              }),
              let trailingSpacing = fieldContainer.constraints.first(where: {
                  $0.secondItem === searchField && $0.secondAttribute == .trailing && $0.firstAttribute == .leading
              }),
              let settingsButton = trailingSpacing.firstItem as? NSButton else { return }
        self.settingsButton = settingsButton

        if let cell = searchField.cell as? NSSearchFieldCell {
            cell.searchButtonCell = nil
            cell.cancelButtonCell = nil
        }
        searchField.delegate = self
        searchFieldFrame.wantsLayer = true
        searchFieldFrame.translatesAutoresizingMaskIntoConstraints = false
        fieldContainer.addSubview(searchFieldFrame, positioned: .below, relativeTo: searchField)

        clearSearchButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear search")
        clearSearchButton.imagePosition = .imageOnly
        clearSearchButton.isBordered = false
        clearSearchButton.toolTip = "Clear search"
        clearSearchButton.target = self
        clearSearchButton.action = #selector(clearSearch)
        clearSearchButton.isHidden = true
        clearSearchButton.translatesAutoresizingMaskIntoConstraints = false
        fieldContainer.addSubview(clearSearchButton)

        searchIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        searchIcon.imageScaling = .scaleProportionallyDown
        searchIcon.translatesAutoresizingMaskIntoConstraints = false
        fieldContainer.addSubview(searchIcon)

        scopeButtons = SearchPlaylistScope.allCases.map { scope in
            let button = NSButton(title: scope.title, target: self, action: #selector(searchScopeChanged(_:)))
            button.tag = scope.rawValue
            button.setButtonType(.toggle)
            button.isBordered = false
            button.alignment = .center
            button.wantsLayer = true
            button.layer?.cornerRadius = 3
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: scope == .playlist ? 60 : 78).isActive = true
            button.heightAnchor.constraint(equalToConstant: 22).isActive = true
            return button
        }

        let scopeControl = NSStackView(views: scopeButtons)
        scopeControl.orientation = .horizontal
        scopeControl.alignment = .centerY
        scopeControl.spacing = 2
        scopeControl.translatesAutoresizingMaskIntoConstraints = false
        fieldContainer.addSubview(scopeControl)

        NSLayoutConstraint.deactivate([leadingSpacing, trailingSpacing])
        NSLayoutConstraint.activate([
            searchIcon.leadingAnchor.constraint(equalTo: fieldContainer.leadingAnchor, constant: leadingSpacing.constant),
            searchIcon.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 14),
            searchIcon.heightAnchor.constraint(equalToConstant: 14),
            searchFieldFrame.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 7),
            searchFieldFrame.topAnchor.constraint(equalTo: searchField.topAnchor),
            searchFieldFrame.bottomAnchor.constraint(equalTo: searchField.bottomAnchor),
            searchField.leadingAnchor.constraint(equalTo: searchFieldFrame.leadingAnchor, constant: 5),
            searchField.trailingAnchor.constraint(equalTo: clearSearchButton.leadingAnchor, constant: -2),
            clearSearchButton.trailingAnchor.constraint(equalTo: searchFieldFrame.trailingAnchor, constant: -3),
            clearSearchButton.centerYAnchor.constraint(equalTo: searchFieldFrame.centerYAnchor),
            clearSearchButton.widthAnchor.constraint(equalToConstant: 18),
            clearSearchButton.heightAnchor.constraint(equalTo: searchFieldFrame.heightAnchor),
            scopeControl.leadingAnchor.constraint(equalTo: searchFieldFrame.trailingAnchor, constant: 8),
            scopeControl.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            settingsButton.leadingAnchor.constraint(equalTo: scopeControl.trailingAnchor, constant: 10)
        ])
    }

    private func configureResultColumns() {
        resultsTable.tableColumn(withIdentifier: .cid_index)?.resizingMask = .userResizingMask
        resultsTable.tableColumn(withIdentifier: .cid_trackName)?.minWidth = 85
        resultsTable.columnAutoresizingStyle = .sequentialColumnAutoresizingStyle
    }

    func updateSearchFieldAppearance() {
        SearchPresentationStyle.applyField(searchField, frame: searchFieldFrame, icon: searchIcon,
                                            clearButton: clearSearchButton)
        settingsButton?.contentTintColor = systemColorScheme.inactiveControlColor
        updateScopeButtonAppearance()
    }

    private func updateScopeButtonAppearance() {
        for button in scopeButtons {
            let selected = button.tag == playlistScope.rawValue
            SearchPresentationStyle.applyChoice(button, selected: selected)
        }
    }

    func beginSearch() {
        playlistScope = preferences.playQueuePreferences.defaultSearchScope
        updateScopeButtonAppearance()
        searchField.stringValue = ""
        searchQuery.text = ""
        clearSearchButton.isHidden = true
        searchSettingsUpdated()

        view.window?.makeKey()
        view.window?.makeFirstResponder(searchField)
    }

    func endSearch() {
        searchGeneration += 1
        resultsTable.reset()
    }

    @objc private func searchScopeChanged(_ sender: NSButton) {
        guard let scope = SearchPlaylistScope(rawValue: sender.tag) else { return }
        playlistScope = scope
        updateScopeButtonAppearance()
        redoSearchIfPossible()
    }

    private func updateSearch() {
        searchGeneration += 1
        let generation = searchGeneration
        let query = SearchQuery()
        query.text = searchQuery.text
        query.type = searchQuery.type
        query.fields = searchQuery.fields
        query.options = searchQuery.options
        let playlists = searchPlaylists

        DispatchQueue.global(qos: .userInitiated).async {
            let matches = playlists.flatMap { $0.search(query).results }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.searchGeneration == generation else { return }
                self.searchResults = SearchResults(scope: .playQueue, matches)
                self.resultsTable.searchUpdated()
                self.resultsTable.reloadData()
                self.resultsTable.startTracking()
                self.updateSummary()
            }
        }
    }

    private func updateSummary() {
        
        if searchResults.hasResults {
            lblSummary.stringValue = "\(searchResults.count) \(searchResults.count == 1 ? "result" : "results")"
        } else {
            lblSummary.stringValue = "0 results"
        }
    }
    
    private func noResultsFound() {
        
        searchGeneration += 1
        lblSummary.stringValue = "0 results"
        searchResults = .noPlayQueueResults
        resultsTable.reset()
        resultsTable.reloadData()
    }
    
    // If no fields to compare or no search text, don't do the search
    private func redoSearchIfPossible() {
        searchQuery.queryPossible ? updateSearch() : noResultsFound()
    }
    
    private func searchSettingsUpdated() {
        
        searchQuery.fields = playQueueUIState.searchSettings.fields
        searchQuery.type = playQueueUIState.searchSettings.type
        searchQuery.options = playQueueUIState.searchSettings.options
        
        redoSearchIfPossible()
    }
    
    @IBAction func searchTextChangeAction(_ sender: Any) {
        
        searchQuery.text = searchField.stringValue
        clearSearchButton.isHidden = searchQuery.text.isEmpty
        searchField.recentSearches.append(searchField.stringValue)
        redoSearchIfPossible()
    }

    func controlTextDidChange(_ notification: Notification) {
        clearSearchButton.isHidden = (searchField.currentEditor()?.string ?? searchField.stringValue).isEmpty
    }

    @objc private func clearSearch() {
        searchField.abortEditing()
        searchField.stringValue = ""
        searchQuery.text = ""
        clearSearchButton.isHidden = true
        noResultsFound()
        view.window?.makeFirstResponder(searchField)
    }
    
    @IBAction func showSettingsAction(_ sender: Any) {
        settingsWindowController.showWindow(self)
    }
    
    @IBAction func searchDoneAction(_ sender: Any) {
        messenger.publish(.Search.done)
    }
}

/// Shared visual rules for search in every presentation mode and confirmation choices.
enum SearchPresentationStyle {
    static func choiceFill(selected: Bool) -> NSColor {
        selected ? systemColorScheme.activeControlColor : systemColorScheme.inactiveControlColor
    }

    static func choiceTitle(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: systemFontScheme.smallFont,
            .foregroundColor: systemColorScheme.backgroundColor
        ])
    }

    static func applyChoice(_ button: NSButton, selected: Bool) {
        button.state = selected ? .on : .off
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 3
        button.layer?.backgroundColor = choiceFill(selected: selected).cgColor
        let title = choiceTitle(button.title)
        button.attributedTitle = title
        button.attributedAlternateTitle = title
    }

    static func applyField(_ field: NSSearchField, frame: NSView, icon: NSImageView, clearButton: NSButton) {
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.font = systemFontScheme.normalFont
        field.textColor = systemColorScheme.primaryTextColor
        field.backgroundColor = systemColorScheme.backgroundColor
        frame.layer?.backgroundColor = systemColorScheme.backgroundColor.cgColor
        frame.layer?.cornerRadius = 4
        frame.layer?.borderWidth = 1
        frame.layer?.borderColor = systemColorScheme.activeControlColor.cgColor
        clearButton.contentTintColor = systemColorScheme.inactiveControlColor
        icon.contentTintColor = systemColorScheme.inactiveControlColor
        let font = NSFontManager.shared.convert(systemFontScheme.normalFont, toHaveTrait: .italicFontMask)
        field.placeholderAttributedString = NSAttributedString(string: "type to find", attributes: [
            .font: font, .foregroundColor: systemColorScheme.secondaryTextColor
        ])
    }
}
