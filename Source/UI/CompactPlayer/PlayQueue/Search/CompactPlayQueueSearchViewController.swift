//
//  CompactPlayQueueSearchViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit

class CompactPlayQueueSearchViewController: NSViewController, NSSearchFieldDelegate {
    
    override var nibName: NSNib.Name? {"CompactPlayQueueSearch"}
    
    @IBOutlet weak var searchField: NSSearchField!
    @IBOutlet weak var resultsTable: CompactPlayQueueSearchResultsTableView!
    @IBOutlet weak var lblSummary: NSTextField!
    
    @IBOutlet weak var btnDone: NSButton!
    
    var onDone: (() -> Void)?
    private var searchScope: SearchPlaylistScope = .playlist
    private var scopeButtons: [NSButton] = []
    private let scopeControl = NSStackView()
    private let searchIcon = NSImageView()
    private let searchFieldFrame = NSView()
    private let clearSearchButton = NSButton()
    private var searchQuery: SearchQuery = SearchQuery()
    
    // Current search results
    private(set) var searchResults: SearchResults!
    
    private lazy var messenger = Messenger(for: self)
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        
        installSearchControls()
        searchField.focusRingType = .none
        resultsTable.selectionHighlightStyle = .none
        resultsTable.searchResultsProvider = { [weak self] in self?.searchResults }
        
        fontSchemesManager.registerObserver(self)
        colorSchemesManager.registerSchemeObserver(self)
    }

    override func viewDidAppear() {
        
        super.viewDidAppear()
        
        prepareForSearch()
    }
    
    func prepareForSearch() {
        _ = view
        searchScope = preferences.playQueuePreferences.defaultSearchScope
        updateScopeButtonAppearance()
        searchField.stringValue = ""
        searchQuery.text = ""
        clearSearchButton.isHidden = true
        noResultsFound()
        view.window?.makeFirstResponder(searchField)
    }

    private func installSearchControls() {
        let host = searchField.superview ?? view
        if let cell = searchField.cell as? NSSearchFieldCell {
            cell.searchButtonCell = nil
            cell.cancelButtonCell = nil
        }
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.deactivate(host.constraints.filter { $0.firstItem === searchField || $0.secondItem === searchField })
        NSLayoutConstraint.deactivate(searchField.constraints.filter { $0.firstAttribute == .width || $0.firstAttribute == .height })
        scopeButtons = SearchPlaylistScope.allCases.map { scope in
            let button = NSButton(title: scope.title, target: self, action: #selector(scopeChanged(_:)))
            button.tag = scope.rawValue
            button.setButtonType(.toggle)
            button.alignment = .center
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: scope == .playlist ? 60 : 78).isActive = true
            button.heightAnchor.constraint(equalToConstant: 22).isActive = true
            return button
        }
        scopeButtons.forEach { scopeControl.addArrangedSubview($0) }
        scopeControl.orientation = .horizontal
        scopeControl.alignment = .centerY
        scopeControl.spacing = 2
        searchFieldFrame.wantsLayer = true
        host.addSubview(searchFieldFrame, positioned: .below, relativeTo: searchField)
        searchIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        searchIcon.imageScaling = .scaleProportionallyDown
        clearSearchButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear search")
        clearSearchButton.imagePosition = .imageOnly
        clearSearchButton.isBordered = false
        clearSearchButton.toolTip = "Clear search"
        clearSearchButton.target = self
        clearSearchButton.action = #selector(clearSearch)
        clearSearchButton.isHidden = true
        for child in [scopeControl, searchIcon, clearSearchButton] { host.addSubview(child) }
        for child in [scopeControl, searchIcon, searchFieldFrame, clearSearchButton] { child.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            scopeControl.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 10),
            scopeControl.topAnchor.constraint(equalTo: host.topAnchor, constant: 8),
            scopeControl.heightAnchor.constraint(equalToConstant: 22),
            searchIcon.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 10),
            searchIcon.centerYAnchor.constraint(equalTo: searchFieldFrame.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 14),
            searchIcon.heightAnchor.constraint(equalToConstant: 14),
            searchFieldFrame.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 7),
            searchFieldFrame.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -10),
            searchFieldFrame.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 8),
            searchFieldFrame.heightAnchor.constraint(equalToConstant: 22),
            searchField.leadingAnchor.constraint(equalTo: searchFieldFrame.leadingAnchor, constant: 5),
            searchField.trailingAnchor.constraint(equalTo: clearSearchButton.leadingAnchor, constant: -2),
            searchField.topAnchor.constraint(equalTo: searchFieldFrame.topAnchor),
            searchField.bottomAnchor.constraint(equalTo: searchFieldFrame.bottomAnchor),
            clearSearchButton.trailingAnchor.constraint(equalTo: searchFieldFrame.trailingAnchor, constant: -3),
            clearSearchButton.centerYAnchor.constraint(equalTo: searchFieldFrame.centerYAnchor),
            clearSearchButton.widthAnchor.constraint(equalToConstant: 18),
            clearSearchButton.heightAnchor.constraint(equalTo: searchFieldFrame.heightAnchor)
        ])
        if let scroll = resultsTable.enclosingScrollView {
            NSLayoutConstraint.deactivate(host.constraints.filter { $0.firstItem === scroll || $0.secondItem === scroll })
            scroll.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                scroll.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                scroll.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                scroll.topAnchor.constraint(equalTo: searchFieldFrame.bottomAnchor, constant: 8),
                scroll.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -40)
            ])
            scroll.borderType = .noBorder
            scroll.drawsBackground = false
            scroll.contentView.drawsBackground = false
            scroll.hasHorizontalScroller = false
            scroll.hasVerticalScroller = true
            scroll.scrollerStyle = .legacy
            scroll.autohidesScrollers = true
            let scroller = PrettyVerticalScroller(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
            scroller.scrollView = scroll
            scroller.clipView = scroll.contentView
            scroller.contentView = resultsTable
            scroller.registerColorSchemeObserver()
            scroll.verticalScroller = scroller
        }
        colorSchemesManager.registerPropertyObserver(self, forProperties: [
            \.backgroundColor, \.activeControlColor, \.inactiveControlColor, \.primaryTextColor, \.secondaryTextColor
        ]) { [weak self] _ in self?.updateSearchBackground() }
        updateSearchBackground()
    }

    private func updateScopeButtonAppearance() {
        for button in scopeButtons {
            SearchPresentationStyle.applyChoice(button, selected: button.tag == searchScope.rawValue)
        }
    }

    private func updateSearchBackground() {
        SearchPresentationStyle.applyField(searchField, frame: searchFieldFrame, icon: searchIcon, clearButton: clearSearchButton)
        updateScopeButtonAppearance()
        let color = systemColorScheme.backgroundColor
        view.wantsLayer = true
        view.layer?.backgroundColor = color.cgColor
        if let box = view as? NSBox { box.fillColor = color }
        resultsTable.setBackgroundColor(color)
        if let scroll = resultsTable.enclosingScrollView {
            for surface in [scroll, scroll.contentView] {
                surface.wantsLayer = true
                surface.layer?.backgroundColor = color.cgColor
            }
            scroll.verticalScroller?.needsDisplay = true
        }
    }

    @objc private func scopeChanged(_ sender: NSButton) {
        guard let scope = SearchPlaylistScope(rawValue: sender.tag) else { return }
        searchScope = scope
        updateScopeButtonAppearance()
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

    override func destroy() {
        
        super.destroy()
        messenger.unsubscribeFromAll()
    }
    
    // Called when any of the search criteria have changed, performs a new search
    private func updateSearch() {
        
        let prefs = preferences.playQueuePreferences
        let lists = playlistCatalog.playlistsForSearch(in: searchScope, includeFavorites: prefs.searchInFavorites,
                                                      includeBookmarks: prefs.searchInBookmarks)
        searchResults = SearchResults(scope: .playQueue, lists.flatMap { $0.search(searchQuery).results })
        
        guard searchResults.hasResults else {
            
            noResultsFound()
            return
        }
        
        lblSummary.stringValue = "\(searchResults.count) \(searchResults.count == 1 ? "result" : "results") found"
        resultsTable.forceUpdateTrackingAreas()
        resultsTable.searchUpdated()
    }
    
    private func noResultsFound() {
        
        lblSummary.stringValue = "No results found"
        searchResults = nil
        resultsTable.reloadData()
        resultsTable.reset()
    }
    
    // If no fields to compare or no search text, don't do the search
    private func redoSearchIfPossible() {
        
        searchQuery.queryPossible ? updateSearch() : noResultsFound()
        resultsTable.reloadData()
    }
    
    @IBAction func searchTextChangeAction(_ sender: Any) {
        
        searchQuery.text = searchField.stringValue
        clearSearchButton.isHidden = searchQuery.text.isEmpty
        searchField.recentSearches.append(searchField.stringValue)
        redoSearchIfPossible()
    }
    
    @IBAction func searchDoneAction(_ sender: Any) {
        if let onDone { onDone() } else { messenger.publish(.View.togglePlayQueue) }
    }
}

extension CompactPlayQueueSearchViewController: ThemeInitialization {
    
    func initTheme() {
        updateSearchBackground()
        
        searchField.font = systemFontScheme.normalFont
        searchField.textColor = systemColorScheme.primaryTextColor
        
        lblSummary.font = systemFontScheme.smallFont
        lblSummary.textColor = systemColorScheme.tertiaryTextColor
        
        resultsTable.colorSchemeChanged()
        btnDone.redraw()
    }
}

extension CompactPlayQueueSearchViewController: FontSchemeObserver {
    
    func fontSchemeChanged() {
        updateSearchBackground()
        
        searchField.font = systemFontScheme.normalFont
        lblSummary.font = systemFontScheme.smallFont
        resultsTable.reloadData()
    }
}

extension CompactPlayQueueSearchViewController: ColorSchemeObserver {
    
    func colorSchemeChanged() {
        updateSearchBackground()
        
        searchField.textColor = systemColorScheme.primaryTextColor
        lblSummary.textColor = systemColorScheme.tertiaryTextColor
        btnDone.redraw()
        
        resultsTable.colorSchemeChanged()
    }
}
