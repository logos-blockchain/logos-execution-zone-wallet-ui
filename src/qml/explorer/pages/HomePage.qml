pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme
import "../Labels.js" as Labels

// The Explorer's home: the recent blocks, newest first, and Load more.
Item {
    id: page

    // --- inputs ---
    property var recentBlocks: []
    // The empty list's words, from ExplorerStatus.describe: the status bar above says why.
    property string emptyText: ""

    // --- outputs ---
    signal blockOpened(var blockId)
    signal loadMoreRequested()

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.medium

        LogosText {
            text: qsTr("Recent Blocks")
            font.pixelSize: Theme.typography.titleText
            font.weight: Theme.typography.weightBold
        }

        ListView {
            id: blockList
            objectName: "lezExplorerRecentBlocks"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.recentBlocks

            delegate: LogosListRow {
                id: blockRow
                required property var modelData
                required property int index
                objectName: "lezExplorerBlockRow" + blockRow.index
                width: ListView.view.width
                title: qsTr("Block #%1").arg(blockRow.modelData.blockId !== undefined ? blockRow.modelData.blockId : "?")
                subtitle: blockRow.modelData.hash || ""
                subtitleElide: Text.ElideMiddle
                caption: Labels.txCount(blockRow.modelData.txCount)
                         + (blockRow.modelData.timestampText ? "  ·  " + blockRow.modelData.timestampText : "")
                showChevron: true
                accessory: LogosBadge {
                    text: Labels.blockStatus(blockRow.modelData.status)
                    color: Labels.blockStatusColor(blockRow.modelData.status, Theme.palette)
                }
                onClicked: page.blockOpened(blockRow.modelData.blockId)
            }

            footer: Item {
                width: blockList.width
                height: loadMore.visible ? loadMore.implicitHeight + Theme.spacing.large : 0

                LogosButton {
                    id: loadMore
                    objectName: "lezExplorerLoadMore"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: Theme.spacing.medium
                    visible: blockList.count > 0
                    text: qsTr("Load more")
                    onClicked: page.loadMoreRequested()
                }
            }

            LogosStateView {
                objectName: "lezExplorerEmpty"
                anchors.fill: parent
                visible: blockList.count === 0
                message: page.emptyText || qsTr("No blocks to show.")
            }
        }
    }
}
