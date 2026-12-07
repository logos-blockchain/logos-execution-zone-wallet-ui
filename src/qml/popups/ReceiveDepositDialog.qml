import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../controls"

// Answers another app's lez.choose_deposit_account request: the user picks which public account receives
// a deposit from the Logos Blockchain. The wallet then hands back the account and its deposit code,
// so the requesting app never handles keys. Public accounts only: deposits arrive public.
LogosDialog {
    id: root

    // Set by the parent right before open().
    property string requesterName: ""
    property var publicAccountModel: null
    // While the parent builds the answer (public key + channel lookup).
    property bool busy: false
    property string errorText: ""

    signal accountChosen(string accountId)
    signal declined()

    // Set when the dialog closes because an answer was sent, so closing doesn't also decline.
    property bool answered: false

    function finish() {
        root.answered = true
        root.busy = false
        root.close()
    }

    // A newer request took this dialog's place while it was open: it answers that one now.
    // Whatever was in progress for the older request is dropped by the parent.
    function retarget(name) {
        root.requesterName = name
        root.busy = false
        root.errorText = ""
    }

    function fail(message) {
        root.busy = false
        root.errorText = message
    }

    readonly property int accountCount: accountCombo.count

    modal: true
    dim: true
    padding: Theme.spacing.large
    closePolicy: root.busy ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
    anchors.centerIn: parent
    width: Math.min(440, parent ? parent.width - 2 * Theme.spacing.large : 440)

    onOpened: {
        root.answered = false
        root.busy = false
        root.errorText = ""
        if (accountCombo.count > 0 && accountCombo.currentIndex < 0)
            accountCombo.currentIndex = 0
    }
    onClosed: if (!root.answered) root.declined()

    contentItem: ColumnLayout {
        objectName: "receiveDepositDialog"
        spacing: Theme.spacing.large

        LogosText {
            text: qsTr("Receive a deposit")
            font.pixelSize: Theme.typography.titleText
            font.weight: Theme.typography.weightBold
            color: Theme.palette.text
        }

        LogosText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
            text: root.requesterName.length > 0
                  ? qsTr("%1 wants to send tokens from the Logos Blockchain into LEZ. Choose the account that receives them.").arg(root.requesterName)
                  : qsTr("Choose the LEZ account that receives tokens from the Logos Blockchain.")
        }

        AccountComboBox {
            id: accountCombo
            objectName: "receiveDepositAccount"
            Layout.fillWidth: true
            model: root.publicAccountModel
            visible: root.accountCount > 0
            enabled: !root.busy
        }

        LogosText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: root.accountCount === 0
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
            text: qsTr("This wallet has no public account yet. Create one on the Accounts tab, then try again.")
        }

        LogosText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.palette.textTertiary
            font.pixelSize: Theme.typography.secondaryText
            text: qsTr("Deposits arrive in a public account once the Logos Blockchain finalizes them, which can take several hours. Shield them afterwards to make them private.")
        }

        LogosSelectableText {
            Layout.fillWidth: true
            wrapMode: TextEdit.WordWrap
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.error
            visible: root.errorText.length > 0
            text: root.errorText
        }

        RowLayout {
            Layout.topMargin: Theme.spacing.medium
            Layout.fillWidth: true
            spacing: Theme.spacing.medium
            Item { Layout.fillWidth: true }
            LogosButton {
                objectName: "receiveDepositCancel"
                text: qsTr("Cancel")
                enabled: !root.busy
                onClicked: root.close()
            }
            LogosButton {
                objectName: "receiveDepositConfirm"
                text: root.busy ? qsTr("Preparing…") : qsTr("Use this account")
                enabled: !root.busy && root.accountCount > 0 && (accountCombo.currentValue || "").length > 0
                onClicked: {
                    root.busy = true
                    root.errorText = ""
                    root.accountChosen(accountCombo.currentValue ?? "")
                }
            }
        }
    }
}
