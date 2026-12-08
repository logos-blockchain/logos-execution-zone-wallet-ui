import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Icons
import Logos.Layouts

import "../controls"
import "../Base58.js" as Base58
import "../Units.js" as Units

// Bridge: withdraw from a public LEZ account to a Logos Blockchain (L1) account. Laid out as
// Send is: From, To and Amount as design-system form fields, then the action.
ColumnLayout {
    id: root

    spacing: Theme.spacing.large

    // --- Public API: data in ---
    property var publicAccountModel: null
    property bool transferPending: false
    // The Blockchain app's answer to Choose in Blockchain app: {n, outcome, address, label}.
    property var receiveAddressAnswer: null
    onReceiveAddressAnswerChanged: d.receiveAddressAnswered(receiveAddressAnswer)

    // --- Public API: signals out (match backend: bridge_withdraw) ---
    signal bridgeWithdrawRequested(string fromAccountId, string bedrockAccountPkHex, string amount)
    signal receiveAddressRequested()

    QtObject {
        id: d

        // LEZ v0.4.1's bridge program takes deposits only: any withdrawal panics ("Withdraws
        // are disabled in the current version of LEZ", logos-execution-zone
        // lez/programs/bridge/src/main.rs). The form stays, greyed out, for the LEZ version
        // that enables them.
        readonly property bool withdrawalsEnabled: false

        readonly property int fromFilterCount: fromCombo.count
        readonly property string fromId: d.fromFilterCount > 0 && fromCombo.currentIndex >= 0 ? (fromCombo.currentValue ?? "") : Base58.decode(manualFromField.text.trim())

        // A key the Blockchain app answered with (blockchain.receive_address). The answer
        // comes from whichever app the person picked and Basecamp doesn't name it, so the
        // field shows "label · short key", read-only, and the help shows the whole key to
        // check. A typed key is used as typed.
        property string pickedKey: ""
        property string chooseNote: ""
        readonly property string typedKey: String(toField.text || "").trim().toLowerCase().replace(/^0x/, "")
        readonly property string to: d.pickedKey.length > 0 ? d.pickedKey : d.typedKey
        readonly property bool toValid: /^[0-9a-f]{64}$/.test(d.to)

        readonly property bool sendEnabled: !root.transferPending && amountField.text.length > 0 && d.toValid && d.fromId.length > 0

        function shortKey(key) {
            return key.length > 16 ? key.slice(0, 8) + "…" + key.slice(-6) : key;
        }
        function pickKey(key, label) {
            d.pickedKey = key;
            // The label is the other app's text: shown, never trusted, and kept short so
            // the key stays in view.
            const name = String(label || "").trim();
            const shown = name.length > 32 ? name.slice(0, 31) + "…" : name;
            toField.text = (shown.length > 0 ? shown + "  ·  " : "") + d.shortKey(key);
        }
        function clearTo() {
            d.pickedKey = "";
            toField.text = "";
        }
        // The backend asks the Blockchain app (blockchain.receive_address); its answer comes back
        // as receiveAddressAnswer.
        function chooseInBlockchainApp() {
            d.chooseNote = "";
            root.receiveAddressRequested();
        }
        function receiveAddressAnswered(a) {
            // Only a 64-hex key reaches here as "ok": the backend refuses anything else.
            if (!a)
                return;
            if (a.outcome === "ok")
                d.pickKey(a.address, a.label);
            else if (a.outcome === "unavailable")
                d.chooseNote = qsTr("The Blockchain app isn't installed, or this version can't pick an account. Paste the public key instead.");
            else if (a.outcome === "cancelled")
                d.chooseNote = "";
            else if (a.outcome === "failed" || a.outcome === "timeout")
                d.chooseNote = qsTr("Couldn't reach the Blockchain app. Try again, or paste the public key instead.");
            else
                d.chooseNote = qsTr("The Blockchain app didn't return a public key. Paste it instead.");
        }
    }

    LogosNotice {
        objectName: "lezWithdrawDisabled"
        Layout.fillWidth: true
        shown: !d.withdrawalsEnabled
        severity: LogosNotice.Info
        message: qsTr("LEZ doesn't allow withdrawals yet on this version.")
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.large
        enabled: d.withdrawalsEnabled
        opacity: enabled ? 1 : 0.4

        // From: a public account (withdrawals leave from public accounts only).
        LogosFormField {
            Layout.fillWidth: true
            label: qsTr("From")

            AccountComboBox {
                id: fromCombo
                objectName: "lezBridgeFrom"
                Layout.fillWidth: true
                model: root.publicAccountModel
                visible: d.fromFilterCount > 0
            }

            LogosTextField {
                id: manualFromField
                Layout.fillWidth: true
                placeholderText: qsTr("Paste or type from account ID")
                visible: d.fromFilterCount === 0
            }
        }

        // To: the Logos Blockchain account's public key, typed or picked in the Blockchain app.
        LogosFormField {
            Layout.fillWidth: true
            label: qsTr("To")
            help: d.pickedKey.length > 0 ? qsTr("From the app you picked. Check the key: %1").arg(d.pickedKey) : d.chooseNote
            error: d.pickedKey.length === 0 && d.typedKey.length > 0 && !d.toValid ? qsTr("A Logos Blockchain public key is 64 hex characters.") : ""

            // The field and Choose in Blockchain app side by side, as Send's To and My
            // accounts; stacked when there isn't room for both.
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
                    readOnly: d.pickedKey.length > 0
                    rightPadding: clearTo.visible ? clearTo.width + Theme.spacing.medium : Theme.spacing.medium
                    placeholderText: qsTr("Recipient's Logos Blockchain public key (hex)")

                    LogosIconButton {
                        id: clearTo
                        objectName: "lezBridgeToClear"
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spacing.small
                        anchors.verticalCenter: parent.verticalCenter
                        visible: toField.text.length > 0
                        flat: true
                        size: Theme.size.controlXSmall
                        iconSize: Theme.size.iconSmall
                        iconSource: LogosIcons.close
                        onClicked: d.clearTo()
                    }
                }

                // Ask the Blockchain app for one of the user's own accounts
                // (blockchain.receive_address) instead of pasting a key.
                LogosButton {
                    objectName: "withdrawChooseAccount"
                    Layout.fillWidth: toRow.columns === 1
                    text: qsTr("Choose in Blockchain app")
                    onClicked: d.chooseInBlockchainApp()
                }
            }
        }

        // Amount, the token inside the field, what the account has under it.
        LogosFormField {
            objectName: "lezBridgeAvailable"
            Layout.fillWidth: true
            label: qsTr("Amount")
            help: fromCombo.visible && fromCombo.currentBalance.length > 0 ? qsTr("%1 available").arg(Units.format(fromCombo.currentBalance)) : ""

            LogosTextField {
                id: amountField
                objectName: "lezBridgeAmount"
                Layout.fillWidth: true
                rightPadding: unitLabel.implicitWidth + 2 * Theme.spacing.medium
                // Follows the locale too: the validator refuses the other
                // separator, so a hardcoded "0.00" would show an example the
                // field will not accept wherever ',' is the decimal point.
                placeholderText: "0" + Qt.locale().decimalPoint + "00"
                validator: RegularExpressionValidator {
                    regularExpression: Units.inputRegExp()
                }

                LogosText {
                    id: unitLabel
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spacing.medium
                    anchors.verticalCenter: parent.verticalCenter
                    text: Units.SYMBOL
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
            }
        }
    }

    LogosButton {
        objectName: "lezBridgeWithdraw"
        Layout.fillWidth: true
        text: root.transferPending ? qsTr("Sending…") : qsTr("Bridge")
        font.pixelSize: Theme.typography.secondaryText
        enabled: d.withdrawalsEnabled && d.sendEnabled
        opacity: d.withdrawalsEnabled ? 1 : 0.4
        onClicked: {
            const amount = Units.normalizeInput(amountField.text.trim());
            if (d.fromId.length > 0 && d.toValid && amount.length > 0)
                root.bridgeWithdrawRequested(d.fromId, d.to, amount);
        }
    }
}
