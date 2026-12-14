import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme

// The Explorer's status, when there is something to say: catching up, starting, or something
// wrong, and, when the node behind it isn't answering, a way to act on it. The words come from
// the top view (ExplorerStatus.describe), the same ones the header chip shows.
RowLayout {
    id: root

    // { title, line, tone, nodeOffline } (ExplorerStatus.describe).
    property var status: ({})

    signal openBlockchainAppRequested

    objectName: "explorerStatusBar"
    Layout.fillWidth: true
    // Up to date needs no bar: the header chip says so.
    visible: (root.status.line || "").length > 0 && root.status.tone !== "ok"
    spacing: Theme.spacing.medium

    LogosNotice {
        objectName: "explorerStatusNotice"
        Layout.fillWidth: true
        shown: true
        severity: root.status.tone === "error" ? LogosNotice.Error : LogosNotice.Info
        title: root.status.title || ""
        message: root.status.line || ""
    }

    LogosButton {
        objectName: "explorerOpenBlockchainAppButton"
        visible: root.status.nodeOffline === true
        text: qsTr("Open Blockchain app")
        variant: LogosButton.Variant.Primary
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.openBlockchainAppRequested()
    }
}
