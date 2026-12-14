import QtQuick

// Test fixture: tests/intents.mjs asks through the backend and reads `outcome`.
Rectangle {
    id: root
    objectName: "probe.root"
    color: "white"

    readonly property var backend: logos.module("lez_intent_probe")
    property bool ready: false

    Connections {
        target: logos
        function onViewModuleReadyChanged(moduleName, isReady) {
            if (moduleName === "lez_intent_probe") root.ready = isReady && root.backend !== null
        }
    }
    Component.onCompleted: root.ready = root.backend !== null && logos.isViewModuleReady("lez_intent_probe")

    // For the doc-tests, which call methods on the view and read its properties.
    function ask(intent, paramsJson) { root.backend.ask(intent, paramsJson) }
    // The channel the latest "ok" answer named, "" for none.
    readonly property string answeredChannel: {
        if (!root.ready || root.backend.resultJson.length === 0) return ""
        try { return String(JSON.parse(root.backend.resultJson).channel_id || "") } catch (e) { return "" }
    }

    Text {
        objectName: "probe.outcome"
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.ready ? "Outcome: " + root.backend.outcome : "Backend: connecting"
    }
}
