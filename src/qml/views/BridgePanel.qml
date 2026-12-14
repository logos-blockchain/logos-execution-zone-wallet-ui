pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"

// Bridge: the two directions between LEZ and the Logos Blockchain (L1), picked like Send's
// transfer types. LEZ → L1 is made here; L1 → LEZ is made in the Blockchain app, which that
// side opens (blockchain.bridge) with the account picked here.
ColumnLayout {
    id: root

    spacing: Theme.spacing.medium

    // --- Public API: data in ---
    property var publicAccountModel: null
    property string channelId: ""
    // Public accounts by account id (hex): { commitment, initialKey, onChain }.
    property var accountInfo: ({})
    // How the last L1 → LEZ bridge request went, in words.
    property string bridgeInNote: ""
    property bool bridgeInNoteIsError: false
    property string networkKey: ""
    property string networkName: ""
    property bool transferPending: false
    // The Blockchain app's answer to LEZ → L1's Choose in Blockchain app.
    property var receiveAddressAnswer: null
    // Which direction is open, so a result shows only under the one that sent it.
    readonly property string formKey: "bridge:" + directionBar.currentIndex

    // --- Public API: signals out ---
    signal bridgeWithdrawRequested(string fromAccountId, string bedrockAccountPkHex, string amount)
    signal accountInfoWanted(string accountIdHex)
    signal bridgeInRequested(string accountIdHex, string label)
    signal receiveAddressRequested()

    QtObject {
        id: d
        readonly property var descriptions: [
            qsTr("Bridge from a public account to a Logos Blockchain (L1) account."),
            qsTr("Bridge from the Logos Blockchain (L1) into a public account. It is made "
                 + "in the Blockchain app, which this opens for you.")
        ]
    }

    PillTabBar {
        id: directionBar
        objectName: "lezBridgeDirection"
        Layout.fillWidth: true
        spacing: Theme.spacing.small
        currentIndex: 0
        PillTabButton { text: qsTr("LEZ → L1") }
        PillTabButton { text: qsTr("L1 → LEZ") }
    }

    LogosText {
        objectName: "lezBridgeDescription"
        Layout.fillWidth: true
        Layout.bottomMargin: Theme.spacing.medium
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: d.descriptions[Math.max(0, directionBar.currentIndex)]
        color: Theme.palette.textSecondary
        font.pixelSize: Theme.typography.secondaryText
    }

    // One direction at a time, each as tall as its own content: the page scrolls, not this.
    WithdrawPanel {
        Layout.fillWidth: true
        visible: directionBar.currentIndex === 0
        publicAccountModel: root.publicAccountModel
        transferPending: root.transferPending
        receiveAddressAnswer: root.receiveAddressAnswer
        onBridgeWithdrawRequested: (fromId, pk, amount) => root.bridgeWithdrawRequested(fromId, pk, amount)
        onReceiveAddressRequested: root.receiveAddressRequested()
    }

    // Made the first time L1 → LEZ is opened, not when the dashboard loads: it asks for the
    // picked account's key as soon as it exists.
    Loader {
        id: depositLoader
        Layout.fillWidth: true
        visible: directionBar.currentIndex === 1
        active: false
        sourceComponent: DepositPanel {
            objectName: "lezBridgeDeposit"
            publicAccountModel: root.publicAccountModel
            channelId: root.channelId
            networkKey: root.networkKey
            networkName: root.networkName
            accountInfo: root.accountInfo
            bridgeNote: root.bridgeInNote
            bridgeNoteIsError: root.bridgeInNoteIsError
            onAccountInfoWanted: (accountIdHex) => root.accountInfoWanted(accountIdHex)
            onBridgeInRequested: (accountIdHex, label) => root.bridgeInRequested(accountIdHex, label)
        }
    }

    Connections {
        target: directionBar
        function onCurrentIndexChanged() { if (directionBar.currentIndex === 1) depositLoader.active = true }
    }
}
