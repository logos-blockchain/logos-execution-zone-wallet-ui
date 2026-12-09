pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme
import "components"
import "pages"

// The LEZ app's Explorer tab. Data in, signals out: the chain's state and the shown page's data
// come from the top view (ExecutionZoneWalletView), which makes every call. This view keeps
// only its navigation, a browser-style history of pages { key, type, param, query }, and asks
// for a page's data (pageDataWanted) each time it shows one. Works with no wallet open.
Rectangle {
    id: root
    color: Theme.palette.background

    // --- inputs ---
    // Recent blocks, newest first, and the chain's height, as the Explorer last read them.
    property var recentBlocks: []
    property var chainHeight: 0
    // "Connected" once the chain can be read: search waits for it.
    property string connectionStatus: ""
    // The Explorer's status in words (ExplorerStatus.describe): { chip, title, line, tone,
    // nodeOffline, readable, homeState, homeError }.
    property var status: ({})
    // The network the Explorer reads and from where, e.g. "Devnet · the network's indexer".
    property string sourceLine: ""
    // The shown page's data, as the top view answered pageDataWanted:
    // { key, loaded, value, txs, txsLoaded }. Ignored unless `key` is the shown page's.
    property var pageData: ({})

    // --- outputs ---
    // A block, transaction or account page is shown: its data is wanted. `quietly` when it
    // is asked again for a page already shown (a transaction waiting for a block), so the
    // page keeps what it shows meanwhile.
    signal pageDataWanted(var page, bool quietly)
    // Search for `query`; answer with searchAnswered() and the same ticket.
    signal searchRequested(int ticket, string query)
    signal loadMoreRequested()
    signal openBlockchainAppRequested()

    // --- navigation, for the top view ("View in explorer", "Explore the chain") ---
    function navigateBlock(id) { d.navigateTo({ type: "block", param: id }) }
    function navigateTx(hash) { d.navigateTo({ type: "tx", param: hash }) }
    function navigateAccount(id) { d.navigateTo({ type: "account", param: id }) }
    function goHome() { d.navigateTo({ type: "home" }) }

    // The answer to searchRequested. Only the latest search counts, and only while the page it
    // was sent from is still shown: an answer to an earlier query, or one that arrives after Home,
    // Back or another page was opened, is dropped. One hit opens it; several, or none, show the
    // results (or reload the results page in place).
    function searchAnswered(ticket, query, results) {
        const pending = d.pendingSearch
        if (!pending || pending.ticket !== ticket || pending.query !== query)
            return
        d.pendingSearch = null
        if (d.histIndex !== pending.histIndex || d.current.key !== pending.fromKey)
            return
        const r = {
            blocks: results && results.blocks ? results.blocks : [],
            transactions: results && results.transactions ? results.transactions : [],
            accounts: results && results.accounts ? results.accounts : []
        }
        const total = r.blocks.length + r.transactions.length + r.accounts.length
        if (pending.inPlace) {
            const h = d.history.slice()
            h[d.histIndex] = { key: "search:" + query, type: "search", param: r, query: query }
            d.history = h
            d.render()
        } else if (total === 1) {
            if (r.blocks.length === 1)
                root.navigateBlock(r.blocks[0].blockId)
            else if (r.transactions.length === 1)
                root.navigateTx(r.transactions[0].hash)
            else
                root.navigateAccount(r.accounts[0].accountId)
        } else {
            d.navigateTo({ type: "search", param: r, query: query })
        }
    }

    Component.onCompleted: root.goHome()

    QtObject {
        id: d

        property var history: []
        property int histIndex: -1
        readonly property var current: d.histIndex >= 0 ? d.history[d.histIndex] : ({})
        // The page on screen: `current` as it was when last rendered, so a page on its way
        // out never sees the next page's parameters.
        property var shown: ({})
        // The shown page's data, once the top view has answered for this page.
        readonly property var answer: root.pageData && root.pageData.key === d.shown.key
                                    ? root.pageData : ({})

        // The home page's empty list still words itself from these.
        readonly property string syncState: root.status.homeState || ""
        readonly property string syncError: root.status.homeError || ""
        readonly property bool nodeUnreachable: root.status.nodeOffline === true

        // The search waited for: { ticket, query, inPlace, histIndex, fromKey }, or null.
        property var pendingSearch: null
        property int searchTickets: 0
        function sendSearch(query, inPlace) {
            const ticket = ++d.searchTickets
            d.pendingSearch = { ticket: ticket, query: query, inPlace: inPlace,
                                histIndex: d.histIndex, fromKey: d.current.key }
            root.searchRequested(ticket, query)
        }

        function keyOf(page) {
            if (page.type === "home")
                return "home"
            if (page.type === "search")
                return "search:" + page.query
            return page.type + ":" + String(page.param)
        }

        function navigateTo(page) {
            page.key = d.keyOf(page)
            // Asked again for the page already shown (View in explorer pressed twice): load it
            // afresh, so a transaction that wasn't in a block a minute ago is looked up again.
            if (d.current.key === page.key) {
                d.reload()
                return
            }
            const h = d.history.slice(0, d.histIndex + 1)
            h.push(page)
            d.history = h
            d.histIndex = h.length - 1
            d.render()
        }

        // Load the page shown again, as a browser's reload: a block or transaction that wasn't
        // there a minute ago is looked up afresh. Search results run their query again in place.
        function reload() {
            if (d.histIndex < 0)
                return
            if (d.current.type === "search")
                d.sendSearch(d.current.query, true)
            else
                d.render()
        }

        function search(query) {
            if (query && query.trim().length > 0)
                d.sendSearch(query.trim(), false)
        }

        function goBack() {
            if (d.histIndex > 0) {
                d.histIndex--
                d.render()
            }
        }
        function goForward() {
            if (d.histIndex < d.history.length - 1) {
                d.histIndex++
                d.render()
            }
        }

        // A fresh page each time, so its own state (a transaction's retries) starts over.
        function render() {
            if (d.histIndex < 0)
                return
            // Another page is shown: a search still out is no longer wanted.
            d.pendingSearch = null
            const type = d.current.type
            pageLoader.active = false
            d.shown = d.current
            pageLoader.sourceComponent = type === "block" ? blockPage
                                       : type === "tx" ? txPage
                                       : type === "account" ? accountPage
                                       : type === "search" ? searchPage
                                       : homePage
            pageLoader.active = true
            if (type === "block" || type === "tx" || type === "account")
                root.pageDataWanted(d.shown, false)
        }
    }

    Component {
        id: homePage
        ExHomePage {
            recentBlocks: root.recentBlocks
            syncState: d.syncState
            syncError: d.syncError
            nodeUnreachable: d.nodeUnreachable
            onBlockOpened: (blockId) => root.navigateBlock(blockId)
            onLoadMoreRequested: root.loadMoreRequested()
        }
    }
    Component {
        id: blockPage
        ExBlockPage {
            blockId: d.shown.param
            loaded: d.answer.loaded === true
            block: d.answer.value || ({})
            onBlockOpened: (blockId) => root.navigateBlock(blockId)
            onTxOpened: (hash) => root.navigateTx(hash)
        }
    }
    Component {
        id: txPage
        ExTransactionPage {
            txHash: d.shown.param
            loaded: d.answer.loaded === true
            tx: d.answer.value || ({})
            onAccountOpened: (accountId) => root.navigateAccount(accountId)
            onRetryRequested: root.pageDataWanted(d.shown, true)
        }
    }
    Component {
        id: accountPage
        ExAccountPage {
            accountId: d.shown.param
            loaded: d.answer.loaded === true
            account: d.answer.value || ({})
            txsLoaded: d.answer.txsLoaded === true
            txs: d.answer.txs || []
            onTxOpened: (hash) => root.navigateTx(hash)
        }
    }
    Component {
        id: searchPage
        ExSearchResultsPage {
            results: d.shown.param || ({})
            query: d.shown.query || ""
            onBlockOpened: (blockId) => root.navigateBlock(blockId)
            onTxOpened: (hash) => root.navigateTx(hash)
            onAccountOpened: (accountId) => root.navigateAccount(accountId)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.spacing.large
        spacing: Theme.spacing.medium

        // Back / forward / refresh / home, then search on the same row; search takes its own
        // row when the window is too narrow for both.
        GridLayout {
            Layout.fillWidth: true
            columns: width < Theme.breakpoints.tablet ? 1 : 2
            columnSpacing: Theme.spacing.medium
            rowSpacing: Theme.spacing.small

            ExNavigationBar {
                objectName: "lezExplorerNav"
                canGoBack: d.histIndex > 0
                canGoForward: d.histIndex < d.history.length - 1
                onBackClicked: d.goBack()
                onForwardClicked: d.goForward()
                onRefreshClicked: d.reload()
                onHomeClicked: root.goHome()
            }

            // The query and Search, stacked when there isn't room for both side by side.
            // Enter searches, as the button does.
            GridLayout {
                id: searchRow
                Layout.fillWidth: true
                columns: width < Theme.breakpoints.tablet / 2 ? 1 : 2
                columnSpacing: Theme.spacing.small
                rowSpacing: Theme.spacing.small
                // Only searchable once the sequencer is actually answering.
                enabled: root.connectionStatus === "Connected"

                LogosSearchBar {
                    id: searchBar
                    objectName: "lezExplorerSearchField"
                    Layout.fillWidth: true
                    placeholderText: searchRow.enabled
                        ? qsTr("Block number, block hash, tx hash or account")
                        : qsTr("Connect a sequencer to search…")
                    onSubmitted: (text) => d.search(text)
                }
                LogosButton {
                    objectName: "lezExplorerSearchButton"
                    Layout.fillWidth: searchRow.columns === 1
                    text: qsTr("Search")
                    enabled: searchBar.text.trim().length > 0
                    onClicked: d.search(searchBar.text)
                }
            }
        }

        // Which network the Explorer reads, and from where.
        LogosText {
            objectName: "lezExplorerSource"
            Layout.fillWidth: true
            text: root.sourceLine
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
            elide: Text.ElideRight
        }

        StatusBar {
            status: root.status
            onOpenBlockchainAppRequested: root.openBlockchainAppRequested()
        }

        Loader {
            id: pageLoader
            objectName: "lezExplorerPage"
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
