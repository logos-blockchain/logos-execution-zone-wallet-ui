import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"

// Settings, in blocks as Send and Bridge are: the wallet's network and file (set when it was
// created, shown so they can be checked), and how to use another wallet or network.
ColumnLayout {
    id: root

    property var walletBackend: null
    property string networkName: ""
    property string sequencerAddr: ""
    property string storagePath: ""
    property int labelPixelSize: Theme.typography.primaryText

    spacing: Theme.spacing.medium

    // A value to check or copy: in an input-like box, the middle elided when it's long.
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

    component Note: LogosText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: Theme.palette.textSecondary
        font.pixelSize: Theme.typography.secondaryText
    }

    FieldBlock {
        objectName: "lezSettingsNetwork"
        label: root.networkName.length ? qsTr("Network: %1").arg(root.networkName) : qsTr("Network")
        labelPixelSize: root.labelPixelSize
        Note { text: qsTr("The sequencer this wallet talks to.") }
        Value { value: root.sequencerAddr }
    }

    FieldBlock {
        objectName: "lezSettingsFile"
        label: qsTr("Wallet file")
        labelPixelSize: root.labelPixelSize
        Note { text: qsTr("Where this wallet is kept on this computer.") }
        Value { value: root.storagePath }
    }

    // No button yet: the wallet core can't close an open wallet, so opening or creating
    // another one from here would fail. Once it can, this becomes a button to the start screen.
    FieldBlock {
        objectName: "lezSettingsSwitch"
        label: qsTr("Another wallet or network")
        labelPixelSize: root.labelPixelSize
        Note {
            text: qsTr("A wallet stays open until you quit Basecamp. To use another wallet, or "
                       + "a wallet on another network: quit Basecamp, open it again, open LEZ and "
                       + "choose <b>Create new or unlock other wallet</b>.")
            textFormat: Text.StyledText
        }
    }

}
