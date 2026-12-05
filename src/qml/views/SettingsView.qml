import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

// Settings, as form fields like Send and Bridge: the wallet's network and file (set when it
// was created, shown so they can be checked), and how to use another wallet or network.
ColumnLayout {
    id: root

    property string networkName: ""
    property string sequencerAddr: ""
    property string storagePath: ""

    spacing: Theme.spacing.large

    // A value to check or copy: in an input-like box, the middle elided when it's long.
    component Value: Rectangle {
        id: valueBox
        property string value: ""
        Layout.fillWidth: true
        implicitHeight: Theme.size.controlLarge
        radius: Theme.spacing.radiusSmall
        color: Theme.palette.backgroundSecondary
        border.width: Theme.size.borderWidth
        border.color: Theme.palette.backgroundElevated
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.spacing.medium
            anchors.rightMargin: Theme.spacing.small
            spacing: Theme.spacing.small
            LogosText {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: valueBox.value.length > 0 ? valueBox.value : qsTr("Unknown")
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

    LogosFormField {
        objectName: "lezSettingsNetwork"
        Layout.fillWidth: true
        label: root.networkName.length ? qsTr("Network: %1").arg(root.networkName) : qsTr("Network")
        help: qsTr("The sequencer this wallet talks to.")
        Value {
            value: root.sequencerAddr
        }
    }

    LogosFormField {
        objectName: "lezSettingsFile"
        Layout.fillWidth: true
        label: qsTr("Wallet file")
        help: qsTr("Where this wallet is kept on this computer.")
        Value {
            value: root.storagePath
        }
    }

    // No button yet: the wallet core can't close an open wallet, so opening or creating
    // another one from here would fail. Once it can, this becomes a button to the start screen.
    LogosFormField {
        objectName: "lezSettingsSwitch"
        Layout.fillWidth: true
        label: qsTr("Another wallet or network")
        LogosText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
            textFormat: Text.StyledText
            text: qsTr("A wallet stays open until you quit Basecamp. To use another wallet, or " + "a wallet on another network: quit Basecamp, open it again, open LEZ and " + "choose <b>Create new or unlock other wallet</b>.")
        }
    }
}
