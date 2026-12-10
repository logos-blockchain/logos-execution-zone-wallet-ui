pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Layouts
import Logos.Theme
import "../../controls"
import "../Labels.js" as Labels
import "../../Units.js" as Units

// One transaction, by type: public (program, message, fee caps) or privacy-preserving
// (private actions, proof, fee paid in the proof); then the accounts it touches.
Item {
    id: page

    // --- inputs ---
    property string txHash: ""
    // The transaction as the Explorer answered ({} when it has none), once `loaded`.
    property var tx: ({})
    property bool loaded: false

    // --- outputs ---
    signal accountOpened(string accountId)
    // Ask for the transaction again: it is in no block yet.
    signal retryRequested

    QtObject {
        id: d

        readonly property string txType: page.tx.type || ""
        readonly property bool found: Object.keys(page.tx).length > 0
        readonly property bool isPublic: d.txType === "Public"
        readonly property bool isPrivate: d.txType === "PrivacyPreserving"
        readonly property bool hasFee: page.tx.fee !== undefined
        readonly property var accounts: page.tx.accounts !== undefined ? page.tx.accounts : []

        // One field of the fee, as text ("" when the transaction doesn't declare it).
        function fee(name) {
            return page.tx.fee && page.tx.fee[name] !== undefined ? String(page.tx.fee[name]) : "";
        }

        // A transaction just sent ("View in explorer" right after Send) is in no block yet:
        // LEZ makes one about once a minute. Ask again every 5 s for 3 minutes, so it shows
        // up without a manual retry. A new page (another transaction, or a reload) starts over.
        property int tries: 0
        readonly property int maxTries: 36
        readonly property bool waitingForBlock: page.loaded && !d.found && d.tries < d.maxTries
    }

    Timer {
        interval: 5000
        repeat: true
        running: d.waitingForBlock
        onTriggered: {
            d.tries++;
            page.retryRequested();
        }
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
                text: qsTr("Transaction Details")
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
            }

            LogosStateView {
                Layout.fillWidth: true
                visible: !page.loaded
                kind: LogosStateView.Loading
                title: qsTr("Loading the transaction…")
            }
            // Still asking (see the Timer above): say so, so nobody reloads by hand.
            LogosStateView {
                objectName: "explorerTxWaiting"
                Layout.fillWidth: true
                visible: d.waitingForBlock
                kind: LogosStateView.Loading
                title: qsTr("Not in a block yet")
                message: qsTr("LEZ makes a block about once a minute. Checking again every 5 s.")
            }
            // Three minutes without it. The Explorer can't tell a transaction no block has
            // included yet from one that doesn't exist, so it says both, and offers a retry.
            LogosStateView {
                objectName: "explorerTxNotFound"
                Layout.fillWidth: true
                visible: page.loaded && !d.found && !d.waitingForBlock
                title: qsTr("Not in a block yet, or doesn't exist")
                rightActions: [
                    LogosButton {
                        objectName: "explorerTxRetry"
                        text: qsTr("Check again")
                        onClicked: {
                            d.tries = 0;
                            page.retryRequested();
                        }
                    }
                ]
            }

            LogosGroupBox {
                objectName: "lezExplorerTxDetails"
                Layout.fillWidth: true
                visible: page.loaded && d.found

                // Labels beside the values on a wide page, above them on a narrow one. Read-only
                // details, not a form to fill in: as wide as the page.
                LogosFormLayout {
                    width: parent.width
                    maximumWidth: scroll.availableWidth

                    LogosFormField {
                        label: qsTr("Hash")
                        CopyableValue {
                            objectName: "lezExplorerTxHash"
                            value: page.tx.hash || ""
                        }
                    }
                    LogosFormField {
                        label: qsTr("Type")
                        RowLayout {
                            LogosBadge {
                                text: Labels.txType(d.txType)
                                color: Labels.txTypeColor(d.txType, Theme.palette)
                            }
                            Item {
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // Public.
                    LogosFormField {
                        visible: d.isPublic
                        label: qsTr("Program Account")
                        CopyableValue {
                            value: page.tx.programAccountId || ""
                        }
                    }
                    LogosFormField {
                        visible: d.isPublic && !!page.tx.message
                        label: qsTr("Message")
                        CopyableValue {
                            value: page.tx.message || ""
                        }
                    }
                    LogosFormField {
                        visible: d.isPublic && !page.tx.message
                        label: qsTr("Message")
                        LogosText {
                            text: qsTr("(empty)")
                            color: Theme.palette.textMuted
                        }
                    }
                    LogosFormField {
                        visible: d.isPublic || d.isPrivate
                        label: qsTr("Signatures")
                        LogosText {
                            text: String(page.tx.signatureCount !== undefined ? page.tx.signatureCount : 0)
                        }
                    }

                    // Privacy-preserving. Each private action bundles a nullifier, root,
                    // commitment and encrypted post-state.
                    LogosFormField {
                        visible: d.isPrivate
                        label: qsTr("Private Actions")
                        LogosText {
                            text: String(page.tx.privateActionsCount !== undefined ? page.tx.privateActionsCount : 0)
                        }
                    }
                    LogosFormField {
                        visible: d.isPrivate
                        label: qsTr("Proof Size")
                        LogosText {
                            text: qsTr("%1 bytes").arg(page.tx.proofSizeBytes !== undefined ? page.tx.proofSizeBytes : 0)
                        }
                    }
                    LogosFormField {
                        visible: d.isPrivate
                        label: qsTr("Validity Window")
                        LogosText {
                            text: "[" + (page.tx.validityWindowStart !== undefined ? page.tx.validityWindowStart : 0) + ", " + (page.tx.validityWindowEnd !== undefined ? page.tx.validityWindowEnd : 0) + ")"
                        }
                    }
                }
            }

            // Fee declaration (public transactions only). These are the declared caps, not
            // the amount actually charged; absent for fee-exempt (system) transactions.
            LogosGroupBox {
                objectName: "lezExplorerTxFee"
                Layout.fillWidth: true
                visible: page.loaded && d.isPublic
                title: qsTr("Fee Declaration")

                LogosFormLayout {
                    width: parent.width
                    maximumWidth: scroll.availableWidth

                    LogosText {
                        visible: !d.hasFee
                        text: qsTr("Fee-exempt (system transaction)")
                        wrapMode: Text.Wrap
                        color: Theme.palette.textMuted
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Payer")
                        CopyableValue {
                            value: d.fee("payer")
                        }
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Gas Limit")
                        LogosText {
                            text: d.fee("gasLimit")
                        }
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Tip")
                        LogosText {
                            text: Units.format(d.fee("tip")) || d.fee("tip")
                        }
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Max Fee")
                        LogosText {
                            text: Units.format(d.fee("maxFee")) || d.fee("maxFee")
                        }
                    }
                }
            }

            // A privacy-preserving fee is paid inside the proof, so the amount and payer stay
            // private; only the refund target is public.
            LogosGroupBox {
                objectName: "lezExplorerTxPrivateFee"
                Layout.fillWidth: true
                visible: page.loaded && d.isPrivate
                title: qsTr("Fee")

                LogosFormLayout {
                    width: parent.width
                    maximumWidth: scroll.availableWidth

                    LogosText {
                        visible: !d.hasFee
                        text: qsTr("No fee declared")
                        wrapMode: Text.Wrap
                        color: Theme.palette.textMuted
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Paid")
                        LogosText {
                            text: qsTr("In proof (private)")
                        }
                    }
                    LogosFormField {
                        visible: d.fee("refundTo").length > 0
                        label: qsTr("Refund To")
                        CopyableValue {
                            value: d.fee("refundTo")
                        }
                    }
                    LogosFormField {
                        visible: d.hasFee
                        label: qsTr("Fallback Action")
                        LogosText {
                            text: page.tx.fee && page.tx.fee.hasFallback ? qsTr("Yes") : qsTr("No")
                        }
                    }
                }
            }

            LogosText {
                visible: page.loaded && d.accounts.length > 0
                text: qsTr("Accounts (%1)").arg(d.accounts.length)
                font.pixelSize: Theme.typography.titleText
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
                        value: accountRow.modelData.balance !== undefined ? (Units.format(String(accountRow.modelData.balance)) || String(accountRow.modelData.balance)) : ""
                        showChevron: true
                        onClicked: page.accountOpened(accountRow.modelData.accountId)
                    }
                }
            }
        }
    }
}
