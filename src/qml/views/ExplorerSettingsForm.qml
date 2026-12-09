import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Layouts
import Logos.Theme

import "../controls"

// The Explorer's own sequencer: the node it reads (and, shown, the channel, which comes from the
// wallet's network), the raw config behind them, Save & restart, and Delete cache. Data in, signals out: the top view saves and deletes,
// and says how it went in `reply`. Shown in Settings.
ColumnLayout {
    id: root
    objectName: "lezExplorerSettingsForm"

    // --- inputs ---
    // The config in effect ("" before the first save) and the built-in default. The fields
    // are filled from them once, as the form is created.
    property string configText: ""
    property string defaultConfig: ""
    // How the last save or cache delete went: { text, isError, savedJson }.
    property var reply: ({})
    // The LEZ channel the Explorer follows (64 hex, "" if not known yet). It comes from the
    // wallet's network, whatever the config says, so it is shown, not edited.
    property string channelId: ""
    // The Explorer reads the network's indexer: these settings aren't used meanwhile, so Save &
    // restart and Delete cache, which would start the unused sequencer, are off.
    property bool usesIndexer: false

    // --- outputs ---
    // A config to write and restart the sequencer with (JSON, the node URL merged in).
    signal saveRequested(string json)
    // Delete the sequencer's local index and re-sync; asked only after a second tap.
    signal resetCacheRequested

    spacing: Theme.spacing.medium

    Component.onCompleted: {
        const base = root.configText.length > 0 ? root.configText : root.defaultConfig;
        d.populateFrom(base);
        d.seedEditor(base);
    }

    onReplyChanged: {
        if (root.reply.text !== undefined)
            d.setStatus(root.reply.text, root.reply.isError === true);
        if (root.reply.savedJson) {
            d.seedEditor(root.reply.savedJson);
            d.resetPending = false;
        }
    }

    QtObject {
        id: d

        property string status: ""
        property bool statusIsError: false
        // Armed by the first "Delete cache" tap; a second tap actually wipes.
        property bool confirmingReset: false
        // True once the raw JSON is edited; that text then becomes the base document that
        // Save merges the form fields into.
        property bool jsonDirty: false
        // Set by "Reset to default" until a save goes through: Save then starts from the
        // default the editor shows, not from the saved config, and saves even when the fields
        // match what is saved (a broken saved config is what a reset is for).
        property bool resetPending: false
        property bool advancedOpen: false
        property bool seedingEditor: false

        function setStatus(message, isError) {
            d.statusIsError = isError;
            d.status = message;
        }

        // Set the editor's text without counting it as an edit.
        function seedEditor(text) {
            d.seedingEditor = true;
            editor.text = text;
            d.seedingEditor = false;
            d.jsonDirty = false;
        }

        // Fill the fields from a config JSON string (missing keys => empty).
        function populateFrom(json) {
            let obj = {};
            try {
                obj = JSON.parse(json);
            } catch (e) {
                obj = {};
            }
            // The sequencer's config: bedrock_config.node_url. The old indexer's addr still reads.
            const bc = obj.bedrock_config || {};
            addrInput.text = bc.node_url || bc.addr || "";
        }

        // "" when the fields are valid, else the first problem.
        function validateFields() {
            if (!/^https?:\/\/.+/.test(addrInput.text.trim()))
                return qsTr("The node address must start with http:// or https://.");
            return "";
        }

        function resetToDefault() {
            d.confirmingReset = false;
            d.populateFrom(root.defaultConfig);
            d.seedEditor(root.defaultConfig);
            d.resetPending = true;
            d.setStatus("", false);
        }

        // Delete the sequencer's local index and re-sync: the first tap arms, a second one
        // confirms (it wipes the index).
        function resetCache() {
            if (root.usesIndexer)
                return;
            // Nothing to reset to until a config has been saved: don't arm, point at Save.
            if (root.configText.length === 0) {
                d.confirmingReset = false;
                d.setStatus(qsTr("Save a sequencer config first, then you can delete the cache."), true);
                return;
            }
            if (!d.confirmingReset) {
                d.confirmingReset = true;
                d.setStatus(qsTr("Click “Confirm delete” to wipe the local index and re-sync from scratch."), true);
                return;
            }
            d.confirmingReset = false;
            root.resetCacheRequested();
        }

        // Merge the form's keys into the base JSON (the edited raw JSON, or the default after a
        // reset, else the saved config) and ask to save and restart. Other keys (auth, cross_zone,
        // bridge_lock_holdings, ...) are kept.
        function save() {
            // A save cancels a pending cache-delete confirmation.
            d.confirmingReset = false;
            if (root.usesIndexer)
                return;
            const problem = d.validateFields();
            if (problem !== "") {
                d.setStatus(problem, true);
                return;
            }

            const base = d.jsonDirty || d.resetPending ? editor.text : (root.configText.length > 0 ? root.configText : root.defaultConfig);
            let obj;
            try {
                obj = JSON.parse(base);
            } catch (e) {
                d.setStatus(qsTr("Invalid JSON in the advanced editor: %1").arg(e), true);
                return;
            }
            if (typeof obj !== "object" || obj === null || Array.isArray(obj)) {
                d.setStatus(qsTr("Config must be a JSON object."), true);
                return;
            }

            if (typeof obj.bedrock_config !== "object" || obj.bedrock_config === null || Array.isArray(obj.bedrock_config))
                obj.bedrock_config = {};
            obj.bedrock_config.node_url = addrInput.text.trim();
            delete obj.bedrock_config.addr;
            delete obj.channel_id;
            // Old indexer options: the v0.4 sequencer rejects unknown fields, so a config
            // carrying them doesn't load at all.
            delete obj.allow_chain_reset;
            delete obj.consensus_info_polling_interval;

            const out = JSON.stringify(obj, null, 4);

            // Edits that cancel out (or a Save with nothing touched) shouldn't bounce the
            // sequencer: compared as JSON, so formatting alone doesn't force a restart.
            if (root.configText.length > 0 && !d.resetPending) {
                try {
                    if (JSON.stringify(JSON.parse(root.configText)) === JSON.stringify(obj)) {
                        d.seedEditor(out);
                        d.setStatus("", false);
                        return;
                    }
                } catch (e)
                // An unparseable stored config counts as changed.
                {}
            }

            root.saveRequested(out);
        }
    }

    LogosFormField {
        Layout.fillWidth: true
        label: qsTr("Logos Blockchain node")
        error: addrInput.text.trim() === "" || /^https?:\/\/.+/.test(addrInput.text.trim()) ? "" : qsTr("Must start with http:// or https://")
        LogosTextField {
            id: addrInput
            objectName: "lezExplorerNodeUrl"
            placeholderText: "http://localhost:8080"
        }
    }

    LogosFormField {
        objectName: "lezExplorerChannel"
        Layout.fillWidth: true
        label: qsTr("LEZ channel")
        help: qsTr("Comes from the wallet's network.")
        CopyableValue {
            visible: root.channelId.length > 0
            value: root.channelId
        }
        LogosText {
            visible: root.channelId.length === 0
            text: qsTr("Not known yet")
            color: Theme.palette.textTertiary
        }
    }

    // Advanced: the raw JSON, for auth / cross_zone / bridge_lock_holdings. Folded by default.
    LogosText {
        objectName: "lezExplorerAdvanced"
        text: (d.advancedOpen ? "▾ " : "▸ ") + qsTr("Advanced: raw config JSON")
        color: Theme.palette.textSecondary
        font.pixelSize: Theme.typography.secondaryText
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            onTapped: d.advancedOpen = !d.advancedOpen
        }
    }

    LogosScrollView {
        visible: d.advancedOpen
        Layout.fillWidth: true
        Layout.preferredHeight: 6 * Theme.size.controlLarge

        LogosTextArea {
            id: editor
            objectName: "lezExplorerConfigJson"
            font.pixelSize: Theme.typography.secondaryText
            onTextChanged: if (!d.seedingEditor)
                d.jsonDirty = true
        }
    }

    LogosText {
        objectName: "lezExplorerIndexerNote"
        Layout.fillWidth: true
        visible: root.usesIndexer
        wrapMode: Text.WordWrap
        color: Theme.palette.textSecondary
        font.pixelSize: Theme.typography.secondaryText
        text: qsTr("Not used while the Explorer reads this network's indexer, so Save & restart " + "and Delete cache are off.")
    }

    // The destructive one apart at the start, Save last: one row while they fit, stacked
    // full width when they don't (Save last, where the thumb is). The settings column is at
    // most 560 wide, which the row would take for a phone: it stacks only when they don't fit.
    LogosButtonRow {
        objectName: "lezExplorerSettingsActions"
        Layout.fillWidth: true
        Layout.topMargin: Theme.spacing.small
        stackOnPhone: false
        leftActions: [
            LogosButton {
                objectName: "lezExplorerDeleteCache"
                enabled: !root.usesIndexer
                text: d.confirmingReset ? qsTr("Confirm delete") : qsTr("Delete cache")
                onClicked: d.resetCache()
            }
        ]
        rightActions: [
            LogosButton {
                objectName: "lezExplorerReset"
                text: qsTr("Reset to default")
                onClicked: d.resetToDefault()
            },
            LogosButton {
                objectName: "lezExplorerSave"
                variant: LogosButton.Variant.Primary
                enabled: !root.usesIndexer
                text: qsTr("Save & restart")
                onClicked: d.save()
            }
        ]
    }

    LogosText {
        objectName: "lezExplorerSettingsStatus"
        Layout.fillWidth: true
        visible: text.length > 0
        text: d.status
        wrapMode: Text.WordWrap
        color: d.statusIsError ? Theme.palette.error : Theme.palette.success
        font.pixelSize: Theme.typography.secondaryText
    }
}
