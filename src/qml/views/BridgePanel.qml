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

    // Whether the side on screen sends anything from this wallet (only LEZ → L1 does), so the
    // parent shows send-only controls such as the fee review only then.
    readonly property bool sendsFromHere: directionBar.currentIndex === 0

    spacing: Theme.spacing.large

    PillTabBar {
        id: directionBar
        objectName: "bridgeDirection"
        Layout.fillWidth: true
        currentIndex: 0
        // Short enough for a phone; the panel under each says what L1 is.
        PillTabButton { text: qsTr("LEZ → L1") }
        PillTabButton { text: qsTr("L1 → LEZ") }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: directionBar.currentIndex
        onCurrentIndexChanged: if (currentIndex === 1) depositLoader.active = true

        WithdrawPanel {
            publicAccountModel: root.publicAccountModel
            transferPending: root.transferPending
            onBridgeWithdrawRequested: (fromId, bedrockAccountPkHex, amount) => root.bridgeWithdrawRequested(fromId, bedrockAccountPkHex, amount)
        }

        // Created the first time L1 → LEZ is opened, not when the dashboard loads: it looks up
        // a deposit code as soon as it exists.
        Loader {
            id: depositLoader
            active: false
            sourceComponent: DepositInfoPanel {
                publicAccountModel: root.publicAccountModel
                depositCode: root.depositCode
                channelId: root.depositChannelId
                loading: root.depositLoading
                onDepositAccountSelected: (accountId) => root.depositAccountSelected(accountId)
            }
        }
    }
}
