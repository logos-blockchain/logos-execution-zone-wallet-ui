pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Layouts
import Logos.Theme
import "../../controls"
import "../Labels.js" as Labels
import "../../Units.js" as Units

// One account: its balance and nonce, its actor states, then its latest transactions.
Item {
    id: page

    // --- inputs ---
    property string accountId: ""
    // The account as the Explorer answered, once `loaded`; its transactions once `txsLoaded`.
    property var account: ({})
    property bool loaded: false
    property var txs: []
    property bool txsLoaded: false

    // --- outputs ---
    signal txOpened(string hash)

    QtObject {
        id: d
        // The Explorer answers an unknown account with its id alone.
        readonly property bool found: Object.keys(page.account).length > 1
        // Per-program actor states; the native balance lives in the native token program's.
        readonly property var actorStates: page.account && page.account.actorStates ? page.account.actorStates : []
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
                text: qsTr("Account Details")
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosStateView {
                Layout.fillWidth: true
                visible: !page.loaded
                kind: LogosStateView.Loading
                title: qsTr("Loading the account…")
            }
            LogosStateView {
                objectName: "lezExplorerAccountNotFound"
                Layout.fillWidth: true
                visible: page.loaded && !d.found
                title: qsTr("Account not found")
                message: qsTr("No transaction has touched this account yet.")
            }

            LogosGroupBox {
                objectName: "lezExplorerAccountDetails"
                Layout.fillWidth: true
                visible: page.loaded && d.found

                // Labels beside the values on a wide page, above them on a narrow one. Read-only
                // details, not a form to fill in: as wide as the page.
                LogosFormLayout {
                    width: parent.width
                    maximumWidth: scroll.availableWidth

                    LogosFormField {
                        label: qsTr("Account ID")
                        CopyableValue {
                            objectName: "lezExplorerAccountId"
                            value: page.account.accountId || ""
                        }
                    }
                    LogosFormField {
                        label: qsTr("Balance")
                        LogosText {
                            text: page.account.balanceValid === false ? qsTr("Invalid encoding") : (Units.format(String(page.account.balance || "0")) || String(page.account.balance || "0"))
                            color: page.account.balanceValid === false ? Theme.palette.textMuted : Theme.palette.success
                        }
                    }
                    LogosFormField {
                        label: qsTr("Nonce")
                        LogosText {
                            text: page.account.nonce || "0"
                        }
                    }
                }
            }

            LogosText {
                visible: page.loaded && d.found
                text: qsTr("Actor States (%1)").arg(d.actorStates.length)
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosText {
                visible: page.loaded && d.found && d.actorStates.length === 0
                text: qsTr("No actor states.")
                color: Theme.palette.textMuted
                font.pixelSize: Theme.typography.secondaryText
            }

            Repeater {
                model: d.actorStates
                delegate: LogosGroupBox {
                    id: actorState
                    required property var modelData
                    Layout.fillWidth: true

                    LogosFormLayout {
                        width: parent.width
                        maximumWidth: scroll.availableWidth

                        LogosFormField {
                            label: qsTr("Program Account")
                            CopyableValue {
                                value: actorState.modelData.programAccountId || ""
                            }
                        }
                        LogosFormField {
                            label: qsTr("Data Size")
                            LogosText {
                                text: qsTr("%1 bytes").arg(actorState.modelData.dataSizeBytes !== undefined ? actorState.modelData.dataSizeBytes : 0)
                            }
                        }
                    }
                }
            }

            LogosText {
                visible: page.loaded && d.found
                text: qsTr("Transaction History")
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosText {
                visible: page.txsLoaded && page.txs.length === 0 && d.found
                text: qsTr("No transactions found.")
                color: Theme.palette.textMuted
                font.pixelSize: Theme.typography.secondaryText
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: page.txs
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
