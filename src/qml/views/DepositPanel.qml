import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"
import "../Base58.js" as Base58
import "../Format.js" as Format
import "../Units.js" as Units

// L1 → LEZ. The bridge is made in the Blockchain app, not here. A Blockchain app that provides
// blockchain.bridge opens on its Bridge page with the account picked here as the recipient: one
// button. An older one can't, so the steps by hand (its Channel Deposit form, one action at a
// time, in its order and its words, with the two values it needs) stay below, folded.
//
// The Blockchain app has no recipient field. The recipient travels in the deposit's
// metadata, which LEZ reads as borsh DepositMetadata { recipient: Identified(Key(key)) }:
// 0x01 (Identified), 0x00 (Key), 0x00 (Schnorr), then the account's 32-byte key commitment,
// in base58 (the layout since LEZ key rotation, logos-execution-zone#1135).
ColumnLayout {
    id: root

    spacing: Theme.spacing.medium

    property var publicAccountModel: null
    property var walletBackend: null
    property string channelId: ""
    // The wallet's network ("Testnet", "Devnet", ...): the deposit must be made on the Logos
    // Blockchain that network's LEZ runs on.
    property string networkName: ""
    property int labelPixelSize: Theme.typography.primaryText

    property string publicKeyHex: ""
    readonly property string metadata: publicKeyHex.length === 64
                                       ? Base58.encode("010000" + publicKeyHex) : ""
    readonly property bool onTestnet: networkName === "Testnet"

    // The steps by hand, folded unless asked for or the Blockchain app can't take the request.
    property bool manualOpen: false
    property string bridgeNote: ""
    property bool bridgeNoteIsError: false

    function bridgeInBlockchainApp() {
        root.bridgeNote = ""
        if (typeof logos === "undefined" || typeof logos.request !== "function") {
            root.bridgeNote = qsTr("This Basecamp can't ask other apps. Bridge by hand below.")
            root.bridgeNoteIsError = true
            root.manualOpen = true
            return
        }
        const accountHex = String(accountPicker.currentValue || "")
        // The same answer this wallet gives to lez.deposit_target, so the Blockchain app
        // reads one shape whichever side starts.
        logos.request("blockchain.bridge", {
            account_id: Base58.encode(accountHex),
            account_id_hex: accountHex,
            key_commitment_hex: root.publicKeyHex,
            deposit_code: root.metadata,
            channel_id: root.channelId,
            sequencer: root.walletBackend ? String(root.walletBackend.sequencerAddr || "") : ""
        }, function (res) {
            if (res && res.ok) {
                root.bridgeNote = qsTr("Opened in the Blockchain app: choose the amount there and confirm.")
                root.bridgeNoteIsError = false
            } else if (res && res.error === "cancelled") {
                root.bridgeNote = qsTr("Cancelled.")
                root.bridgeNoteIsError = false
            } else {
                root.bridgeNote = qsTr("Your Blockchain app can't take a bridge request yet. Bridge by hand below.")
                root.bridgeNoteIsError = true
                root.manualOpen = true
            }
        })
    }

    function loadKey() {
        root.publicKeyHex = ""
        if (!root.walletBackend || !accountPicker.currentValue) return
        logos.watch(root.walletBackend.getPublicAccountKey(accountPicker.currentValue),
            function (key) { root.publicKeyHex = /^[0-9a-fA-F]{64}$/.test(key || "") ? key.toLowerCase() : "" },
            function (err) { root.publicKeyHex = "" })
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
            Layout.preferredWidth: 22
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

    // A value to paste elsewhere: in an input-like box, with copy.
    component Value: Rectangle {
        id: valueBox
        property string value: ""
        Layout.fillWidth: true
        implicitHeight: 40
        radius: Theme.spacing.radiusSmall
        color: Theme.palette.backgroundInset
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 6
            LogosText {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: valueBox.value.length > 0 ? valueBox.value : qsTr("Not known yet")
                color: valueBox.value.length > 0 ? Theme.palette.text : Theme.palette.textTertiary
                font.family: Theme.typography.mono
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosCopyButton {
                visible: valueBox.value.length > 0
                value: valueBox.value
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


    FieldBlock {
        label: qsTr("Bridge")
        labelPixelSize: root.labelPixelSize

        Action {
            number: 1
            text: qsTr("Choose the account to receive it.")
            AccountComboBox {
                id: accountPicker
                objectName: "lezDepositAccount"
                Layout.fillWidth: true
                model: root.publicAccountModel
                onCurrentValueChanged: root.loadKey()
            }
            Hint {
                text: qsTr("Bridged tokens arrive public. To make them private, shield them "
                           + "afterwards on Send.")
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
                enabled: root.metadata.length > 0 && root.channelId.length > 0
                onClicked: root.bridgeInBlockchainApp()
            }
            Hint {
                objectName: "lezBridgeNote"
                visible: root.bridgeNote.length > 0
                color: root.bridgeNoteIsError ? Theme.palette.warning : Theme.palette.textSecondary
                text: root.bridgeNote
            }
            Hint {
                visible: !root.onTestnet
                color: Theme.palette.warning
                text: qsTr("This wallet is on %1: the node must be on the %1 Logos "
                           + "Blockchain, or the bridge won't reach it.")
                      .arg(root.networkName.length ? root.networkName : qsTr("another network"))
            }
        }
    }

    // An older Blockchain app has no Bridge page: its Channel Deposit form, by hand.
    LogosButton {
        objectName: "lezBridgeByHandToggle"
        Layout.alignment: Qt.AlignLeft
        variant: LogosButton.Variant.Secondary
        text: root.manualOpen ? qsTr("Hide the steps by hand")
                              : qsTr("Using an older Blockchain app? Bridge by hand")
        onClicked: root.manualOpen = !root.manualOpen
    }

    FieldBlock {
        visible: root.manualOpen
        label: qsTr("By hand, in the Blockchain app")
        labelPixelSize: root.labelPixelSize

        Action {
            number: 2
            text: qsTr("Open the Blockchain app and make sure the node is running.")
            Hint {
                visible: !root.onTestnet
                color: Theme.palette.warning
                text: qsTr("This wallet is on %1: the node must be on the %1 Logos "
                           + "Blockchain, or the deposit won't reach it.")
                      .arg(root.networkName.length ? root.networkName : qsTr("another network"))
            }
        }
        Action {
            number: 3
            text: qsTr("Go to <b>Wallet</b> → <b>Channel Deposit</b>.")
        }
        Action {
            number: 4
            text: qsTr("In <b>Deposit from</b>, pick the account holding the tokens.")
        }
        Action {
            number: 5
            text: qsTr("Tick the notes to deposit and press <b>Next</b>.")
            Hint { text: qsTr("A note goes in whole: its full value is deposited.") }
        }
        Action {
            number: 6
            text: root.onTestnet
                  ? qsTr("In <b>Channel ID hex</b>, tick <b>LEZ testnet</b>, or paste:")
                  : qsTr("In <b>Channel ID hex</b>, paste:")
            Value { objectName: "lezDepositChannel"; value: root.channelId }
            Hint {
                visible: !root.onTestnet
                text: qsTr("Not the \"LEZ testnet\" tick: that is testnet's channel.")
            }
        }
        Action {
            number: 7
            text: qsTr("Leave <b>Change goes to</b> and <b>Accounts funding the gas fee</b> "
                       + "as they are, and enter a <b>Max tx fee</b>.")
        }
        Action {
            number: 8
            text: qsTr("In <b>Metadata</b>, paste:")
            Value { objectName: "lezDepositMetadata"; value: root.metadata }
            Hint {
                text: qsTr("It names your account as the recipient. Without it the deposit "
                           + "doesn't reach you.")
            }
        }
        Action {
            number: 9
            text: qsTr("Press <b>Next</b>, check the review, and press <b>Confirm &amp; deposit</b>.")
        }
    }

    FieldBlock {
        label: qsTr("Then")
        labelPixelSize: root.labelPixelSize

        Action {
            number: root.manualOpen ? 10 : 3
            text: qsTr("Wait for it to arrive: about 10 hours. Bridged tokens are credited only "
                           + "once they are final on the Logos Blockchain.")
            RowLayout {
                spacing: 4
                LogosText {
                    text: accountPicker.currentBalance.length > 0
                          ? Units.format(accountPicker.currentBalance) : "—"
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
