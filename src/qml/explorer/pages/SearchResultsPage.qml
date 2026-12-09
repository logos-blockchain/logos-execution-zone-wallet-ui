pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme
import "../Labels.js" as Labels
import "../../Units.js" as Units

// What a search found: blocks, transactions and accounts, each a list.
Item {
    id: page

    // --- inputs ---
    property var results: ({ blocks: [], transactions: [], accounts: [] })
    property string query: ""

    // --- outputs ---
    signal blockOpened(var blockId)
    signal txOpened(string hash)
    signal accountOpened(string accountId)

    QtObject {
        id: d
        readonly property var blocks: page.results && page.results.blocks ? page.results.blocks : []
        readonly property var transactions: page.results && page.results.transactions ? page.results.transactions : []
        readonly property var accounts: page.results && page.results.accounts ? page.results.accounts : []
        readonly property int total: d.blocks.length + d.transactions.length + d.accounts.length
    }

    LogosScrollView {
        id: scroll
        anchors.fill: parent
        contentWidth: availableWidth
        contentHeight: col.implicitHeight + Theme.spacing.large

        ColumnLayout {
            id: col
            width: scroll.availableWidth
            spacing: Theme.spacing.medium

            LogosText {
                text: qsTr("Search Results")
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosStateView {
                objectName: "lezExplorerNoResults"
                Layout.fillWidth: true
                visible: d.total === 0
                title: qsTr("No results")
                message: page.query.length > 0 ? qsTr("Nothing matches \"%1\".").arg(page.query) : ""
            }

            LogosText {
                visible: d.blocks.length > 0
                text: qsTr("Blocks (%1)").arg(d.blocks.length)
                font.pixelSize: Theme.typography.subtitleText
                font.weight: Theme.typography.weightBold
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: d.blocks
                    delegate: LogosListRow {
                        id: blockRow
                        required property var modelData
                        Layout.fillWidth: true
                        title: qsTr("Block #%1").arg(blockRow.modelData.blockId !== undefined ? blockRow.modelData.blockId : "?")
                        subtitle: blockRow.modelData.hash || ""
                        subtitleElide: Text.ElideMiddle
                        caption: Labels.txCount(blockRow.modelData.txCount)
                                 + (blockRow.modelData.timestampText ? "  ·  " + blockRow.modelData.timestampText : "")
                        showChevron: true
                        accessory: LogosBadge {
                            text: Labels.blockStatus(blockRow.modelData.status)
                            color: Labels.blockStatusColor(blockRow.modelData.status, Theme.palette)
                        }
                        onClicked: page.blockOpened(blockRow.modelData.blockId)
                    }
                }
            }

            LogosText {
                visible: d.transactions.length > 0
                text: qsTr("Transactions (%1)").arg(d.transactions.length)
                font.pixelSize: Theme.typography.subtitleText
                font.weight: Theme.typography.weightBold
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: d.transactions
                    delegate: LogosListRow {
                        id: txRow
                        required property var modelData
                        Layout.fillWidth: true
                        title: qsTr("%1 transaction").arg(Labels.txType(txRow.modelData.type))
                        subtitle: txRow.modelData.hash || ""
                        subtitleElide: Text.ElideMiddle
                        showChevron: true
                        onClicked: page.txOpened(txRow.modelData.hash)
                    }
                }
            }

            LogosText {
                visible: d.accounts.length > 0
                text: qsTr("Accounts (%1)").arg(d.accounts.length)
                font.pixelSize: Theme.typography.subtitleText
                font.weight: Theme.typography.weightBold
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: d.accounts
                    delegate: LogosListRow {
                        id: accountRow
                        required property var modelData
                        Layout.fillWidth: true
                        title: qsTr("Account")
                        subtitle: accountRow.modelData.accountId || ""
                        subtitleElide: Text.ElideMiddle
                        caption: Labels.accountDetails(accountRow.modelData)
                        value: accountRow.modelData.balance !== undefined
                               ? (Units.format(String(accountRow.modelData.balance)) || String(accountRow.modelData.balance)) : ""
                        showChevron: true
                        onClicked: page.accountOpened(accountRow.modelData.accountId)
                    }
                }
            }
        }
    }
}
