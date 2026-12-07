import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"
import "../Base58.js" as Base58

// Deposit from the Logos Blockchain into a public account. The deposit itself is made in a
// Logos Blockchain wallet; this shows the two values it needs, with Copy: the deposit code
// (bridge metadata naming the account: base58 of 01 00 00 + its 32-byte key commitment) and the
// channel this wallet's sequencer reads. A Blockchain app that asks for lez.choose_deposit_account gets
// both without any copying.
ColumnLayout {
    id: root

    property var publicAccountModel: null
    readonly property var walletBackend: logos.module("lez_wallet_ui")

    property string keyCommitment: ""
    readonly property string channelId: root.walletBackend ? root.walletBackend.depositChannelId : ""
    property bool loading: false
    readonly property string depositCode: keyCommitment.length === 64
                                          ? Base58.encode("010000" + keyCommitment) : ""

    spacing: Theme.spacing.large

    function refresh() {
        root.keyCommitment = ""
        const accountId = accountCombo.currentValue || ""
        if (!root.walletBackend || accountId.length === 0) return
        root.loading = true
        logos.watch(root.walletBackend.getPublicAccountKey(accountId),
            function (key) {
                root.loading = false
                const k = (key || "").trim().toLowerCase()
                root.keyCommitment = /^[0-9a-f]{64}$/.test(k) ? k : ""
            },
            function () { root.loading = false })
    }

    Component.onCompleted: refresh()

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
            onCurrentValueChanged: root.refresh()
            onCountChanged: if (count > 0 && currentIndex < 0) currentIndex = 0
            Component.onCompleted: if (count > 0 && currentIndex < 0) currentIndex = 0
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
            { label: qsTr("Deposit code"), name: "depositInfoCode" },
            { label: qsTr("Channel"), name: "depositInfoChannel" }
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
                text: modelData.label
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacing.small
                LogosSelectableText {
                    objectName: modelData.name
                    Layout.fillWidth: true
                    wrapMode: TextEdit.WrapAnywhere
                    font.family: Theme.typography.mono
                    font.pixelSize: Theme.typography.secondaryText
                    color: field.value.length > 0 ? Theme.palette.text : Theme.palette.textTertiary
                    text: field.value.length > 0 ? field.value
                                                         : (root.loading ? qsTr("Loading…")
                                                                         : (index === 1 ? qsTr("Unknown for this sequencer") : qsTr("Not available yet")))
                }
                LogosButton {
                    text: qsTr("Copy")
                    enabled: field.value.length > 0 && root.walletBackend !== null
                    onClicked: root.walletBackend.copyToClipboard(field.value)
                }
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
