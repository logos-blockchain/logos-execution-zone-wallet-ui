import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"

// Both directions between LEZ and the Logos Blockchain (L1): a withdrawal is made here; a deposit
// is made in a Logos Blockchain wallet, so that side shows what the deposit needs.
ColumnLayout {
    id: root

    // --- Public API: data in ---
    property var publicAccountModel: null
    property bool transferPending: false

    property string depositCode: ""
    property string depositChannelId: ""
    property bool depositLoading: false

    // --- Public API: signals out ---
    signal bridgeWithdrawRequested(string fromAccountId, string bedrockAccountPkHex, string amount)
    signal depositAccountSelected(string accountId)

    spacing: Theme.spacing.large

    PillTabBar {
        id: directionBar
        objectName: "bridgeDirection"
        Layout.fillWidth: true
        currentIndex: 0
        PillTabButton { text: qsTr("To the Logos Blockchain") }
        PillTabButton { text: qsTr("From the Logos Blockchain") }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: directionBar.currentIndex

        WithdrawPanel {
            publicAccountModel: root.publicAccountModel
            transferPending: root.transferPending
            onBridgeWithdrawRequested: (fromId, bedrockAccountPkHex, amount) => root.bridgeWithdrawRequested(fromId, bedrockAccountPkHex, amount)
        }

        DepositInfoPanel {
            publicAccountModel: root.publicAccountModel
            depositCode: root.depositCode
            channelId: root.depositChannelId
            loading: root.depositLoading
            onDepositAccountSelected: (accountId) => root.depositAccountSelected(accountId)
        }
    }
}
