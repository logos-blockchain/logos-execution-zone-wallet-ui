import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"
import "../Format.js" as Format

// Deposit from the Logos Blockchain into a public account. The deposit itself is made in a
// Logos Blockchain wallet; this shows the two values it needs, with Copy: the deposit code
// (bridge metadata naming the account: base58 of 01 00 00 + its 32-byte key commitment) and the
// channel this release ships for the testnet. A Blockchain app that asks for
// lez.choose_deposit_account gets both without any copying.
ColumnLayout {
    id: root

    // --- Public API: data in ---
    property var publicAccountModel: null
    property string depositCode: ""         // for the selected account, "" while unknown
    property string channelId: ""           // "" when this sequencer's channel isn't known
    property bool loading: false

    // --- Public API: signals out ---
    // The account to show the deposit code for; the parent looks it up.
    signal depositAccountSelected(string accountId)

    spacing: Theme.spacing.large

    LogosText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.typography.secondaryText
        color: Theme.palette.textSecondary
        text: qsTr("To receive tokens from the Logos Blockchain, the sender needs this account's deposit code and the channel. A Blockchain app can also ask this wallet for them directly.")
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.small
        LogosText {
            text: qsTr("Receive into")
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.textSecondary
        }
        AccountComboBox {
            id: accountCombo
            objectName: "depositInfoAccount"
            Layout.fillWidth: true
            model: root.publicAccountModel
            visible: count > 0
            // currentValue, not currentIndex: when accounts arrive after the panel, the index
            // changes before the value does, and an empty id makes the key lookup fail.
            onCurrentValueChanged: root.depositAccountSelected(currentValue || "")
            onCountChanged: if (count > 0 && currentIndex < 0) currentIndex = 0
            Component.onCompleted: {
                if (count > 0 && currentIndex < 0) currentIndex = 0
                root.depositAccountSelected(currentValue || "")
            }
        }
        LogosText {
            visible: accountCombo.count === 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.textSecondary
            text: qsTr("Create a public account first: deposits arrive public.")
        }
    }

    Repeater {
        model: [
            { label: qsTr("Deposit code"), name: "depositInfoCode", unknown: qsTr("Not available yet") },
            { label: qsTr("Channel"), name: "depositInfoChannel", unknown: qsTr("Unknown for this sequencer") }
        ]
        delegate: ColumnLayout {
            id: field
            required property var modelData
            required property int index
            readonly property string value: index === 0 ? root.depositCode : root.channelId
            Layout.fillWidth: true
            spacing: Theme.spacing.small
            visible: accountCombo.count > 0
            LogosText {
                text: field.modelData.label
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }
            // Shortened on screen, copied whole (Format.js says why).
            LogosCopyableText {
                objectName: field.modelData.name
                Layout.fillWidth: true
                text: field.value.length > 0 ? Format.shortenMiddle(field.value, 10, 8)
                                             : (root.loading && field.index === 0 ? qsTr("Loading…")
                                                                                  : field.modelData.unknown)
                copyText: field.value
                showCopyButton: field.value.length > 0
                textColor: field.value.length > 0 ? Theme.palette.text : Theme.palette.textTertiary
                font.family: Theme.typography.mono
                font.pixelSize: Theme.typography.secondaryText
            }
        }
    }

    LogosText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.typography.secondaryText
        color: Theme.palette.textTertiary
        text: qsTr("Paste the deposit code into the deposit's metadata field, never the account address: a deposit to an address is lost. It's credited once the Logos Blockchain finalizes it, which can take several hours.")
    }

    Item { Layout.fillHeight: true }
}
