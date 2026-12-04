import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

import "../Format.js" as Format

// Under Send and Bridge: the proof while it is made, then the outcome as a notice right
// under the button, with the sent transaction one click away in the Explorer. ✕ hides it
// until the next result.
ColumnLayout {
    id: root

    property string transferResult: ""
    property string transferTxHash: ""
    property bool transferResultIsError: false
    property bool transferPending: false
    property bool transferProving: false
    // False on a form the transfer wasn't made from: then this shows nothing.
    property bool fromHere: true

    signal viewInExplorerRequested(string txHash)

    // The result the person closed; a new one shows again, even with the same text.
    property string dismissedResult: ""
    readonly property bool pendingHere: root.fromHere && root.transferPending
    onPendingHereChanged: if (pendingHere) { dismissedResult = ""; elapsed = 0 }
    // Seconds since the send started, so a proof that takes minutes visibly moves.
    property int elapsed: 0
    Timer {
        interval: 1000
        repeat: true
        running: root.pendingHere
        onTriggered: root.elapsed += 1
    }
    function clock(sec) {
        var m = Math.floor(sec / 60), s = sec % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }
    readonly property bool hasResult: root.fromHere && !root.transferPending && root.transferResult.length > 0
    readonly property bool sent: !root.transferResultIsError && root.transferTxHash.length > 0

    // A layout inside a layout fills the height by default: this one takes only its own,
    // or it splits the page with the form above it and leaves half of it empty.
    Layout.fillHeight: false

    spacing: Theme.spacing.small

    RowLayout {
        Layout.fillWidth: true
        visible: root.pendingHere
        spacing: Theme.spacing.small

        LogosSpinner {
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
            running: root.pendingHere
        }
        LogosText {
            Layout.fillWidth: true
            text: root.transferProving
                  ? qsTr("Generating proof… %1. It usually takes 3 to 4 minutes.").arg(root.clock(root.elapsed))
                  : qsTr("Sending…")
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.textSecondary
        }
    }

    LogosNotice {
        id: notice
        objectName: "lezTransferResultNotice"
        Layout.fillWidth: true
        closable: true
        shown: root.hasResult && root.dismissedResult !== root.transferResult
        severity: root.transferResultIsError ? LogosNotice.Error : LogosNotice.Success
        title: root.sent ? qsTr("Sent") : ""
        // A sent transaction is in no block yet: LEZ makes one about once a minute.
        message: root.sent
            ? qsTr("It appears in the Explorer in a couple of minutes, once a block includes it.")
            : root.transferResult
        actions: [
            // The hash with its copy button right after it, level with the Explorer button.
            Item {
                visible: root.sent
                implicitWidth: hashRow.implicitWidth
                implicitHeight: viewButton.implicitHeight
                RowLayout {
                    id: hashRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacing.tiny
                    LogosText {
                        objectName: "lezTransferResultHash"
                        text: qsTr("Tx %1").arg(Format.shortenMiddle(root.transferTxHash, 10, 8))
                        color: Theme.palette.text
                        font.pixelSize: Theme.typography.secondaryText
                    }
                    LogosCopyButton {
                        objectName: "lezTransferResultCopy"
                        value: root.transferTxHash
                    }
                }
            },
            LogosCopyButton {
                objectName: "lezTransferResultCopyError"
                visible: !root.sent
                value: root.transferResult
            },
            LogosButton {
                id: viewButton
                objectName: "lezViewTxInExplorerButton"
                visible: root.sent
                compact: true
                text: qsTr("View in explorer")
                onClicked: root.viewInExplorerRequested(root.transferTxHash)
            }
        ]
        // ✕ sets `shown` itself, which drops the binding above: note what was closed and bind
        // again, so the next result shows.
        onDismissed: {
            root.dismissedResult = root.transferResult
            notice.shown = Qt.binding(function () {
                return root.hasResult && root.dismissedResult !== root.transferResult
            })
        }
    }
}
