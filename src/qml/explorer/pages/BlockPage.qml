pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Layouts
import Logos.Theme
import "../../controls"
import "../Labels.js" as Labels

// One block: its header, then its transactions.
Item {
    id: page

    // --- inputs ---
    property var blockId: 0
    // The block as the Explorer answered ({} when it has none), once `loaded`.
    property var block: ({})
    property bool loaded: false

    // --- outputs ---
    signal blockOpened(var blockId)
    signal txOpened(string hash)

    QtObject {
        id: d
        readonly property bool found: Object.keys(page.block).length > 0
        // The previous block is a link, except before the first one.
        readonly property bool hasPrevious: Number(page.blockId) > 1
        readonly property var transactions: page.block.transactions !== undefined ? page.block.transactions : []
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
                text: qsTr("Block #%1").arg(page.blockId)
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosStateView {
                Layout.fillWidth: true
                visible: !page.loaded
                kind: LogosStateView.Loading
                title: qsTr("Loading the block…")
            }
            LogosStateView {
                objectName: "lezExplorerBlockNotFound"
                Layout.fillWidth: true
                visible: page.loaded && !d.found
                title: qsTr("Block not found")
                message: qsTr("The Explorer has no block #%1 yet.").arg(page.blockId)
            }

            LogosGroupBox {
                objectName: "lezExplorerBlockDetails"
                Layout.fillWidth: true
                visible: page.loaded && d.found

                // Labels beside the values on a wide page, above them on a narrow one. Read-only
                // details, not a form to fill in: as wide as the page.
                LogosFormLayout {
                    width: parent.width
                    maximumWidth: scroll.availableWidth

                    LogosFormField {
                        label: qsTr("Block ID")
                        LogosText {
                            text: String(page.block.blockId !== undefined ? page.block.blockId : "")
                        }
                    }
                    LogosFormField {
                        label: qsTr("Hash")
                        CopyableValue {
                            objectName: "lezExplorerBlockHash"
                            value: page.block.hash || ""
                        }
                    }
                    // The previous hash, and a link to the previous block (none before the first).
                    LogosFormField {
                        label: qsTr("Previous Hash")
                        ColumnLayout {
                            spacing: Theme.spacing.tiny
                            CopyableValue {
                                Layout.fillWidth: true
                                value: page.block.prevBlockHash || ""
                            }
                            LogosLink {
                                objectName: "lezExplorerPreviousBlock"
                                visible: d.hasPrevious
                                text: qsTr("Block #%1").arg(Number(page.blockId) - 1)
                                onActivated: page.blockOpened(Number(page.blockId) - 1)
                            }
                        }
                    }
                    LogosFormField {
                        label: qsTr("Timestamp")
                        LogosText {
                            text: page.block.timestampText || ""
                            wrapMode: Text.Wrap
                        }
                    }
                    LogosFormField {
                        label: qsTr("Status")
                        RowLayout {
                            LogosBadge {
                                text: Labels.blockStatus(page.block.status)
                                color: Labels.blockStatusColor(page.block.status, Theme.palette)
                            }
                            Item {
                                Layout.fillWidth: true
                            }
                        }
                    }
                    LogosFormField {
                        label: qsTr("Transactions")
                        LogosText {
                            text: String(page.block.txCount !== undefined ? page.block.txCount : 0)
                        }
                    }
                }
            }

            LogosText {
                visible: page.loaded && d.transactions.length > 0
                text: qsTr("Transactions (%1)").arg(d.transactions.length)
                font.pixelSize: Theme.typography.titleText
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
        }
    }
}
