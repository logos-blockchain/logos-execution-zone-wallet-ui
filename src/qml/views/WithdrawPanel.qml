import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"
import "../Base58.js" as Base58
import "../Units.js" as Units

Item {
    id: root

    // --- Public API: data in ---
    property var publicAccountModel: null
    property bool transferPending: false

    // --- Public API: signals out (match backend: bridge_withdraw) ---
    signal bridgeWithdrawRequested(string fromAccountId, string bedrockAccountPkHex, string amount)

    readonly property int fromFilterCount: fromCombo.count

    QtObject {
        id: d
        property string pickNote: ""
        readonly property bool sendEnabled: !root.transferPending
                                            && amountField && manualFromField && toField
                                            && amountField.text.length > 0
                                            && toField.text.trim().length > 0
                                            && ((root.fromFilterCount > 0 && fromCombo.currentIndex >= 0)
                                                || (root.fromFilterCount === 0 && manualFromField.text.trim().length > 0))
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.large

        // From: dropdown when public accounts exist, or manual entry when list is empty.
        // Bridge withdrawals only support public sender accounts.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            LogosText {
                text: qsTr("From")
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }

            LogosTextField {
                id: manualFromField
                Layout.fillWidth: true
                placeholderText: qsTr("Paste or type from account ID")
                visible: root.fromFilterCount === 0
            }

            AccountComboBox {
                id: fromCombo
                Layout.fillWidth: true
                model: root.publicAccountModel
                visible: root.fromFilterCount > 0
            }
        }

        // Bedrock (L1) recipient public key
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            LogosText {
                text: qsTr("To (Logos Blockchain public key)")
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacing.small

                LogosTextField {
                    id: toField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Recipient's public key (hex)")
                }

                // Ask a Blockchain app for one of the user's own accounts (blockchain.receive_address)
                // instead of pasting a key. Without such an app the shell offers to install one.
                LogosButton {
                    objectName: "withdrawChooseAccount"
                    text: qsTr("Choose in Blockchain app")
                    onClicked: {
                        d.pickNote = ""
                        logos.request("blockchain.receive_address", {}, function (res) {
                            const key = res.ok && res.data ? String(res.data.address || "").trim().replace(/^0x/, "") : ""
                            if (/^[0-9a-fA-F]{64}$/.test(key))
                                toField.text = key.toLowerCase()
                            else if (!res.ok && res.error === "unavailable")
                                d.pickNote = qsTr("No Blockchain app that can pick an account is installed. Paste the public key instead.")
                            else if (res.ok)
                                d.pickNote = qsTr("The Blockchain app didn't return a public key. Paste it instead.")
                        })
                    }
                }
            }

            LogosText {
                Layout.fillWidth: true
                visible: d.pickNote.length > 0
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
                text: d.pickNote
            }
        }

        // Amount field
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            LogosText {
                text: qsTr("Amount (%1)").arg(Units.SYMBOL)
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }

            LogosTextField {
                id: amountField
                Layout.fillWidth: true
                // Follows the locale too: the validator refuses the other
                // separator, so a hardcoded "0.00" would show an example the
                // field will not accept wherever ',' is the decimal point.
                placeholderText: "0" + Qt.locale().decimalPoint + "00"
                validator: RegularExpressionValidator { regularExpression: Units.inputRegExp() }
            }
        }

        // Withdraw button
        LogosButton {
            Layout.fillWidth: true
            text: qsTr("Withdraw")
            font.pixelSize: Theme.typography.secondaryText
            enabled: d.sendEnabled
            onClicked: {
                var fromId = root.fromFilterCount > 0 && fromCombo.currentIndex >= 0
                        ? (fromCombo.currentValue ?? "")
                        : Base58.decode(manualFromField.text.trim())
                var toAddress = toField.text.trim()
                var amount = Units.normalizeInput(amountField.text.trim())
                if (fromId.length > 0 && toAddress.length > 0 && amount.length > 0)
                    root.bridgeWithdrawRequested(fromId, toAddress, amount)
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
