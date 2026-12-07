import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

import "../controls"
import "../Base58.js" as Base58
import "../Units.js" as Units

// L1 → LEZ. The bridge is made in the Blockchain app, not here: blockchain.bridge opens it on
// its Bridge page with the account picked here as the recipient. The two apps ship together,
// so there are no steps by hand.
//
// The recipient travels in the bridge's metadata, which LEZ reads as borsh DepositMetadata
// { recipient: Identified(Key(key)) }: 0x01 (Identified), 0x00 (Key), 0x00 (Schnorr), then the
// account's 32-byte key commitment, in base58 (the layout since LEZ key rotation,
// logos-execution-zone#1135). This wallet builds it and hands it over with the request.
ColumnLayout {
    id: root

    spacing: Theme.spacing.large

    property var publicAccountModel: null
    property string channelId: ""
    // The wallet's network ("Testnet", "Devnet", ...): the deposit must be made on the Logos
    // Blockchain that network's LEZ runs on.
    property string networkName: ""
    // Public accounts by account id (hex): { commitment, initialKey, onChain }.
    property var accountInfo: ({})
    // How the last bridge request went, in words ("" for none yet).
    property string bridgeNote: ""
    property bool bridgeNoteIsError: false

    // The picked account's key and state are wanted (they arrive in accountInfo).
    signal accountInfoWanted(string accountIdHex)
    // Open the Blockchain app's Bridge with this account as the recipient; the top view
    // builds the request (deposit code, channel, sequencer) and answers in bridgeNote.
    signal bridgeInRequested(string accountIdHex)

    QtObject {
        id: d

        readonly property string accountHex: String(accountPicker.currentValue || "")
        readonly property var info: root.accountInfo[d.accountHex] || ({})
        // The picked account's 32-byte key commitment (64 hex), "" until known.
        readonly property string commitment: /^[0-9a-f]{64}$/.test(d.info.commitment || "") ? d.info.commitment : ""
        // What the bridge carries: base58 of 01 00 00 + the commitment.
        readonly property string metadata: d.commitment.length === 64 ? Base58.encode("010000" + d.commitment) : ""
        readonly property bool onTestnet: root.networkName === "Testnet"
    }

    // One action: its number, what to do, then anything it needs.
    component Action: RowLayout {
        id: action
        property int number: 0
        property string text: ""
        default property alias content: actionExtra.data
        Layout.fillWidth: true
        spacing: Theme.spacing.small

        // A plain number, in a fixed column so the text and what follows line up.
        LogosText {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: Theme.spacing.xlarge
            text: action.number + "."
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small
            LogosText {
                Layout.fillWidth: true
                text: action.text
                textFormat: Text.StyledText
                wrapMode: Text.WordWrap
            }
            ColumnLayout {
                id: actionExtra
                Layout.fillWidth: true
                spacing: Theme.spacing.small
            }
        }
    }

    // Small print under an action.
    component Hint: LogosText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: Theme.palette.textSecondary
        font.pixelSize: Theme.typography.secondaryText
    }

    LogosFormField {
        Layout.fillWidth: true
        label: qsTr("Bridge")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.medium

            Action {
                number: 1
                text: qsTr("Choose the account to receive it.")
                AccountComboBox {
                    id: accountPicker
                    objectName: "lezDepositAccount"
                    Layout.fillWidth: true
                    model: root.publicAccountModel
                    onCurrentValueChanged: if (d.accountHex.length > 0)
                        root.accountInfoWanted(d.accountHex)
                    // Made on first use, so the accounts can already be there: ask for the
                    // one shown, since no change signal follows.
                    Component.onCompleted: if (d.accountHex.length > 0)
                        root.accountInfoWanted(d.accountHex)
                }
                Hint {
                    text: qsTr("Bridged tokens arrive public. To make them private, shield them " + "afterwards on Send.")
                }
            }
            Action {
                number: 2
                text: qsTr("Bridge from the Blockchain app: it opens with this account as the recipient.")
                LogosButton {
                    objectName: "lezBridgeInBlockchainApp"
                    Layout.fillWidth: true
                    text: qsTr("Bridge in Blockchain app")
                    variant: LogosButton.Variant.Primary
                    enabled: d.metadata.length > 0 && root.channelId.length > 0
                    onClicked: root.bridgeInRequested(d.accountHex)
                }
                Hint {
                    objectName: "lezBridgeNote"
                    visible: root.bridgeNote.length > 0
                    color: root.bridgeNoteIsError ? Theme.palette.warning : Theme.palette.textSecondary
                    text: root.bridgeNote
                }
                Hint {
                    objectName: "lezBridgeChannelUnknown"
                    visible: root.channelId.length === 0
                    color: Theme.palette.warning
                    text: qsTr("This release knows the deposit channel for the testnet only, so it can't bridge into %1.").arg(root.networkName.length ? root.networkName : qsTr("this network"))
                }
                Hint {
                    visible: !d.onTestnet
                    color: Theme.palette.warning
                    text: qsTr("This wallet is on %1: the node must be on the %1 Logos " + "Blockchain, or the bridge won't reach it.").arg(root.networkName.length ? root.networkName : qsTr("another network"))
                }
            }
        }
    }

    LogosFormField {
        Layout.fillWidth: true
        label: qsTr("Then")

        Action {
            number: 3
            text: qsTr("Wait for it to arrive: about 10 hours. Bridged tokens are credited only " + "once they are final on the Logos Blockchain.")
            RowLayout {
                spacing: Theme.spacing.tiny
                LogosText {
                    text: accountPicker.currentBalance.length > 0 ? Units.format(accountPicker.currentBalance) : "—"
                    color: Theme.palette.primary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosText {
                    text: qsTr("in this account now")
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
            }
        }
    }
}
