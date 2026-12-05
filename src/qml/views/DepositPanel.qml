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
    property var walletBackend: null
    property string channelId: ""
    // The wallet's network ("Testnet", "Devnet", ...): the deposit must be made on the Logos
    // Blockchain that network's LEZ runs on.
    property string networkName: ""

    QtObject {
        id: d

        property string publicKeyHex: ""
        readonly property string metadata: d.publicKeyHex.length === 64 ? Base58.encode("010000" + d.publicKeyHex) : ""
        readonly property bool onTestnet: root.networkName === "Testnet"

        property string bridgeNote: ""
        property bool bridgeNoteIsError: false

        function bridgeInBlockchainApp() {
            d.bridgeNote = "";
            if (typeof logos === "undefined" || typeof logos.request !== "function") {
                d.bridgeNote = qsTr("This Basecamp can't ask other apps.");
                d.bridgeNoteIsError = true;
                return;
            }
            const accountHex = String(accountPicker.currentValue || "");
            // The same answer this wallet gives to lez.choose_deposit_account, so the
            // Blockchain app reads one shape whichever side starts.
            logos.request("blockchain.bridge", {
                account_id: Base58.encode(accountHex),
                account_id_hex: accountHex,
                key_commitment_hex: d.publicKeyHex,
                deposit_code: d.metadata,
                channel_id: root.channelId,
                sequencer: root.walletBackend ? String(root.walletBackend.sequencerAddr || "") : ""
            }, function (res) {
                if (res && res.ok) {
                    d.bridgeNote = qsTr("Opened in the Blockchain app: choose the amount there and confirm.");
                    d.bridgeNoteIsError = false;
                } else if (res && res.error === "cancelled") {
                    d.bridgeNote = qsTr("Cancelled.");
                    d.bridgeNoteIsError = false;
                } else if (res && res.error === "unavailable") {
                    d.bridgeNote = qsTr("The Blockchain app isn't installed. Install it from Package Manager, then try again.");
                    d.bridgeNoteIsError = true;
                } else {
                    d.bridgeNote = qsTr("The Blockchain app didn't open: %1").arg(res && res.error ? res.error : qsTr("no answer"));
                    d.bridgeNoteIsError = true;
                }
            });
        }

        function loadKey() {
            d.publicKeyHex = "";
            if (!root.walletBackend || !accountPicker.currentValue)
                return;
            logos.watch(root.walletBackend.getPublicAccountKey(accountPicker.currentValue), function (key) {
                d.publicKeyHex = /^[0-9a-fA-F]{64}$/.test(key || "") ? key.toLowerCase() : "";
            }, function (err) {
                d.publicKeyHex = "";
            });
        }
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
                    onCurrentValueChanged: d.loadKey()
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
                    onClicked: d.bridgeInBlockchainApp()
                }
                Hint {
                    objectName: "lezBridgeNote"
                    visible: d.bridgeNote.length > 0
                    color: d.bridgeNoteIsError ? Theme.palette.warning : Theme.palette.textSecondary
                    text: d.bridgeNote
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
