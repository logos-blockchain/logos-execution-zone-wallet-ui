import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Icons

import "../controls"
import "../Base58.js" as Base58
import "../Units.js" as Units

// Bridge: withdraw from a public LEZ account to a Bedrock (L1) account. Laid out as Send is:
// what it does, then From, To and Amount on their own panels, then the action.
ColumnLayout {
    id: root

    spacing: Theme.spacing.medium

    // --- Public API: data in ---
    property var publicAccountModel: null
    property bool transferPending: false
    // The label size Send's selected type uses, so both forms read alike.
    property int labelPixelSize: Theme.typography.primaryText

    // --- Public API: signals out (match backend: bridge_withdraw) ---
    signal bridgeWithdrawRequested(string fromAccountId, string bedrockAccountPkHex, string amount)

    readonly property int fromFilterCount: fromCombo.count

    // LEZ v0.4.1's bridge program takes deposits only: any withdrawal panics ("Withdraws are
    // disabled in the current version of LEZ", logos-execution-zone lez/programs/bridge/src/
    // main.rs). The form stays, greyed out, for the LEZ version that enables them.
    readonly property bool withdrawalsEnabled: false

    QtObject {
        id: d
        readonly property string fromId: root.fromFilterCount > 0 && fromCombo.currentIndex >= 0
                                         ? (fromCombo.currentValue ?? "")
                                         : Base58.decode(manualFromField.text.trim())
        readonly property string to: toField.text.trim()
        readonly property bool sendEnabled: !root.transferPending
                                            && amountField.text.length > 0
                                            && to.length > 0 && fromId.length > 0
    }


    LogosNotice {
        objectName: "lezWithdrawDisabled"
        Layout.fillWidth: true
        shown: !root.withdrawalsEnabled
        severity: LogosNotice.Info
        message: qsTr("LEZ doesn't allow withdrawals yet on this version.")
    }

    // From: a public account (withdrawals leave from public accounts only).
    FieldBlock {
        enabled: root.withdrawalsEnabled
        opacity: enabled ? 1 : 0.4
        label: qsTr("From")
        labelPixelSize: root.labelPixelSize

        LogosTextField {
            id: manualFromField
            Layout.fillWidth: true
            placeholderText: qsTr("Paste or type from account ID")
            visible: root.fromFilterCount === 0
            Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset
        }

        AccountComboBox {
            id: fromCombo
            objectName: "lezBridgeFrom"
            Layout.fillWidth: true
            model: root.publicAccountModel
            visible: root.fromFilterCount > 0
        }
    }

    // To: the Bedrock account's public key, cleared with the round x.
    FieldBlock {
        enabled: root.withdrawalsEnabled
        opacity: enabled ? 1 : 0.4
        label: qsTr("To")
        labelPixelSize: root.labelPixelSize

        // The field and Choose in Blockchain app side by side, as Send's To and My accounts;
        // stacked when there isn't room for both.
        GridLayout {
            id: toRow
            Layout.fillWidth: true
            columns: width < 380 ? 1 : 2
            columnSpacing: Theme.spacing.small
            rowSpacing: Theme.spacing.small

            LogosTextField {
                id: toField
                objectName: "lezBridgeTo"
                Layout.fillWidth: true
                rightPadding: clearTo.visible ? clearTo.width + 16 : 12
                placeholderText: qsTr("Recipient's Logos Blockchain public key (hex)")
                Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset

                Rectangle {
                    id: clearTo
                    objectName: "lezBridgeToClear"
                    visible: toField.text.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20; height: 20; radius: 10
                    color: clearHover.hovered ? Theme.palette.backgroundButton : Theme.palette.backgroundTertiary
                    LogosIcon {
                        anchors.centerIn: parent
                        width: 10; height: 10
                        source: LogosIcons.close
                        color: Theme.palette.text
                    }
                    HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: toField.text = "" }
                }
            }

            // Ask the Blockchain app for one of the user's own accounts
            // (blockchain.receive_address) instead of pasting a key.
            LogosButton {
                objectName: "withdrawChooseAccount"
                Layout.fillWidth: toRow.columns === 1
                text: qsTr("Choose in Blockchain app")
                onClicked: {
                    chooseNote.text = ""
                    logos.request("blockchain.receive_address", {}, function (res) {
                        const key = res.ok && res.data ? String(res.data.address || "").trim().replace(/^0x/, "") : ""
                        if (/^[0-9a-fA-F]{64}$/.test(key))
                            toField.text = key.toLowerCase()
                        else if (!res.ok && res.error === "unavailable")
                            chooseNote.text = qsTr("The Blockchain app isn't installed, or this version can't pick an account. Paste the public key instead.")
                        else if (!res.ok && res.error === "cancelled")
                            chooseNote.text = ""
                        else
                            chooseNote.text = qsTr("The Blockchain app didn't return a public key. Paste it instead.")
                    })
                }
            }
        }

        LogosText {
            id: chooseNote
            Layout.fillWidth: true
            visible: text.length > 0
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.textSecondary
        }
    }

    // Amount, the token inside the field, what the account has under it.
    FieldBlock {
        enabled: root.withdrawalsEnabled
        opacity: enabled ? 1 : 0.4
        label: qsTr("Amount")
        labelPixelSize: root.labelPixelSize

        LogosTextField {
            id: amountField
            objectName: "lezBridgeAmount"
            Layout.fillWidth: true
            rightPadding: unitLabel.implicitWidth + 24
            // Follows the locale too: the validator refuses the other
            // separator, so a hardcoded "0.00" would show an example the
            // field will not accept wherever ',' is the decimal point.
            placeholderText: "0" + Qt.locale().decimalPoint + "00"
            validator: RegularExpressionValidator { regularExpression: Units.inputRegExp() }
            Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset

            LogosText {
                id: unitLabel
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: Units.SYMBOL
                color: Theme.palette.textSecondary
                font.pixelSize: Theme.typography.secondaryText
            }
        }

        RowLayout {
            objectName: "lezBridgeAvailable"
            visible: fromCombo.visible && fromCombo.currentBalance.length > 0
            spacing: 4
            LogosText {
                text: Units.format(fromCombo.currentBalance)
                color: Theme.palette.primary
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosText {
                text: qsTr("available")
                color: Theme.palette.textSecondary
                font.pixelSize: Theme.typography.secondaryText
            }
        }
    }

    LogosButton {
        objectName: "lezBridgeWithdraw"
        Layout.fillWidth: true
        text: root.transferPending ? qsTr("Sending…") : qsTr("Bridge")
        font.pixelSize: Theme.typography.secondaryText
        enabled: root.withdrawalsEnabled && d.sendEnabled
        opacity: root.withdrawalsEnabled ? 1 : 0.4
        onClicked: {
            var amount = Units.normalizeInput(amountField.text.trim())
            if (d.fromId.length > 0 && d.to.length > 0 && amount.length > 0)
                root.bridgeWithdrawRequested(d.fromId, d.to, amount)
        }
    }

}
