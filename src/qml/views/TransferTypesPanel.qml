import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Icons

import "../controls"
import "../Base58.js" as Base58
import "../Format.js" as Format
import "../Units.js" as Units

// Send: the transfer type (which also teaches the four kinds LEZ has), then From, To and
// Amount, each on its own panel, then Send.
Item {
    id: root

    // --- Public API: data in ---
    property var publicAccountModel: null
    property var privateAccountModel: null
    property bool transferPending: false
    // A private send makes a proof first, for minutes: the button says so and counts the time.
    property bool transferProving: false
    property int pendingSeconds: 0
    Timer {
        interval: 1000
        repeat: true
        running: root.transferPending
        onTriggered: root.pendingSeconds += 1
    }
    function clock(sec) {
        var m = Math.floor(sec / 60), s = sec % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }
    // The fee is on the form (estimated, refreshed, editable under Advanced), so Send sends
    // without the confirm dialog.
    readonly property bool previewFee: false
    // Runs a dry run: (slot, args, feeParamsJson, onResult({ok, report, error})). Set by the
    // app; without it the form shows no estimate and Send works as before.
    property var estimateFee: null
    // The last send's outcome (AppView's transfer result): a sent transfer clears the amount.
    property bool lastSendSucceeded: false
    // The fee choice as fee params for the send, "" for the wallet's defaults (Market).
    readonly property string feeParams: d.feeParamsJson()
    // Which form is open, so a result shows only under the transfer type that sent it.
    readonly property string formKey: "send:" + transferTypeBar.currentIndex

    // --- Public API: signals out (match backend: transfer_public, transfer_private, transfer_private_owned, transfer_shielded, transfer_shielded_owned, transfer_deshielded) ---
    signal transferPublicRequested(string fromAccountId, string toAddress, string amount)
    signal transferPrivateRequested(string fromAccountId, string toKeysJsonOrAddress, string amount)
    signal transferPrivateOwnedRequested(string fromAccountId, string toAccountId, string amount)
    signal transferShieldedRequested(string fromAccountId, string toKeysJsonOrAddress, string amount)
    signal transferShieldedOwnedRequested(string fromAccountId, string toAccountId, string amount)
    signal transferDeshieldedRequested(string fromAccountId, string toAccountId, string amount)

    // From an account's page: its kind's transfer type (Public, or Private for a private
    // account) with the account as "from". The person can still change both.
    function preselect(accountId, isPublic) {
        // The form is locked to the send in flight; it opens as it is.
        if (root.transferPending) return
        transferTypeBar.currentIndex = isPublic ? 0 : 1
        // The From list swaps models with the type: pick once it holds the new one.
        Qt.callLater(function () {
            var i = fromCombo.indexOfValue(accountId)
            if (i >= 0) fromCombo.currentIndex = i
        })
    }

    readonly property int fromFilterCount: fromCombo.count
    // The selected type pill's text size, which the form labels (and Bridge's) take.
    readonly property int labelPixelSize: transferTypeBar.font.pixelSize

    QtObject {
        id: d
        readonly property bool isPublicTab: transferTypeBar.currentIndex === 0
        readonly property bool isPrivateTab: transferTypeBar.currentIndex === 1
        readonly property bool isShieldedTab: transferTypeBar.currentIndex === 2
        readonly property bool isDeshieldedTab: transferTypeBar.currentIndex === 3
        // Where the money comes from and goes to, for each type.
        readonly property bool fromPrivate: isPrivateTab || isDeshieldedTab
        readonly property bool toPrivate: isPrivateTab || isShieldedTab

        // One of your own accounts picked as the recipient (hex), with its name for the field.
        property string ownTo: ""
        property string ownToName: ""

        readonly property string fromId: root.fromFilterCount > 0 && fromCombo.currentIndex >= 0
                                         ? (fromCombo.currentValue ?? "")
                                         : Base58.decode(manualFromField.text.trim())
        readonly property string typed: toField.text.trim()
        // A pasted recipient: a public address, or private keys as JSON.
        readonly property bool toValid: ownTo.length > 0
            || (toPrivate ? isValidKeysJson(typed) : typed.length > 0)
        readonly property bool sendEnabled: !root.transferPending
                                            && amountField.text.length > 0 && toValid
                                            && fromId.length > 0

        readonly property var descriptions: [
            qsTr("Public to public. Both accounts and the amount are visible on chain."),
            qsTr("Private to private. Nothing about it is visible on chain: not who, not how much."),
            qsTr("Public to private. The amount leaving your public account is visible; who gets it isn't."),
            qsTr("Private to public. The amount arriving at the public account is visible; who sent it isn't.")
        ]

        // --- The fee, estimated as the form is filled in ---
        // Low / Market / Fast, as the Ethereum wallet names them. Market is the wallet's
        // defaults (no tip, fee rises covered for 5 blocks); Low covers 2 blocks, so less is
        // held; Fast tips the block producer about the Market fee again and covers 10 blocks.
        property string tier: "market"
        property string marketFee: ""     // lepta: what Fast tips
        property var estimate: null       // the dry run for the form as it is now
        property bool estimating: false
        property bool refreshing: false   // a background update; the shown fee stays
        property bool showAdvanced: false
        property bool awaitingResult: false   // this form sent, and the result isn't in yet
        property string estimateError: ""
        // The wallet's error code when the estimate failed: 12 insufficient funds, 21 can't
        // cover the fee, 26 would revert. Those stop Send; anything else (a network hiccup)
        // doesn't, the send itself says what happened.
        property int estimateCode: 0
        readonly property var fee: estimate && estimate.fee ? estimate.fee : null
        readonly property var dryRun: estimate && estimate.dry_run ? estimate.dry_run : null
        readonly property bool publicFee: fee !== null && fee.kind === "public"
        readonly property string feeLepta: dryRun ? String(dryRun.fee_at_head || "") : ""
        // What is held from the payer while the send is pending: the cap a public send declares,
        // the reserve a private one carries.
        readonly property string heldLepta: !fee ? "" : String((publicFee ? fee.max_fee : fee.reserve) || "")
        readonly property string revertReason: dryRun && dryRun.revert_reason ? String(dryRun.revert_reason) : ""
        readonly property string amountLepta: Units.toLepta(Units.normalizeInput(amountField.text.trim()))
        readonly property string totalLepta: feeLepta.length > 0 && amountLepta.length > 0
                                             ? Units.sumLepta([amountLepta, feeLepta]) : ""
        readonly property string balanceLepta: fromCombo.visible ? fromCombo.currentBalance : ""
        readonly property string balanceAfter: totalLepta.length > 0 && balanceLepta.length > 0
                                               ? Units.subLepta(balanceLepta, totalLepta) : ""
        // The sequencer holds the fee cap before it moves the amount, so the account needs the
        // amount plus what's held, not only plus the expected fee.
        readonly property string neededLepta: amountLepta.length === 0 || feeLepta.length === 0 ? ""
            : Units.sumLepta([amountLepta,
                              heldLepta.length > 0 && Units.compareLepta(heldLepta, feeLepta) > 0 ? heldLepta : feeLepta])
        readonly property bool cantCover: neededLepta.length > 0 && balanceLepta.length > 0
                                          && Units.subLepta(balanceLepta, neededLepta).length === 0
        // The most this account can send with this fee: what Max fills in.
        readonly property string sendableLepta: balanceLepta.length === 0 || feeLepta.length === 0 ? ""
            : Units.subLepta(balanceLepta,
                             heldLepta.length > 0 && Units.compareLepta(heldLepta, feeLepta) > 0 ? heldLepta : feeLepta)
        // The least max fee the sequencer accepts for a public send: under it, it refuses.
        readonly property string leastMaxFee: publicFee && dryRun ? String(dryRun.reserve_at_head || "") : ""
        readonly property string advMaxFee: Units.toLepta(Units.normalizeInput(advMaxFeeField.text.trim()))
        readonly property bool maxFeeTooLow: advMaxFee.length > 0 && leastMaxFee.length > 0
                                             && Units.compareLepta(advMaxFee, leastMaxFee) < 0
        // A send the estimate already knows fails: Send stays off.
        readonly property bool blocked: revertReason.length > 0 || cantCover || maxFeeTooLow
                                        || estimateCode === 12 || estimateCode === 21 || estimateCode === 26
        // Ready to send: the form is filled in and the estimate is clean.
        // The fee is calculated (or there's no estimator to calculate it).
        readonly property bool feeReady: !estimating && (estimate !== null || !root.estimateFee)
        readonly property bool valid: sendEnabled && feeReady && !blocked

        function tierParams() {
            if (tier === "low") return JSON.stringify({ headroom_blocks: "2" })
            if (tier === "fast") {
                var p = { headroom_blocks: "10" }
                if (marketFee.length > 0) p.tip = marketFee
                return JSON.stringify(p)
            }
            return ""
        }

        // The tier, then whatever is typed under Advanced on top of it.
        function feeParamsJson() {
            var t = tierParams()
            var p = t ? JSON.parse(t) : {}
            if (isPublicTab && advGasLimitField.text.trim().length > 0)
                p.gas_limit = advGasLimitField.text.trim()
            if (isPublicTab && advMaxFee.length > 0)
                p.max_fee = advMaxFee
            var tip = Units.toLepta(Units.normalizeInput(advTipField.text.trim()))
            if (tip.length > 0)
                p.tip = tip
            if (advHeadroomField.text.trim().length > 0)
                p.headroom_blocks = advHeadroomField.text.trim()
            return Object.keys(p).length > 0 ? JSON.stringify(p) : ""
        }

        // The backend call Send would make for the form as it is: { slot, args }, or null.
        function currentRequest(amountOverride) {
            var amount = amountOverride !== undefined ? amountOverride
                                                      : Units.normalizeInput(amountField.text.trim())
            var own = ownTo.length > 0
            // A picked account goes by its ID; a pasted public address is decoded from
            // Base58; pasted keys go as they are.
            var to = own ? ownTo : (toPrivate ? typed : Base58.decode(typed))
            if (fromId.length === 0 || !to || to.length === 0 || !amount || amount.length === 0 || !toValid)
                return null
            var slot = isPublicTab ? "transferPublic"
                     : isPrivateTab ? (own ? "transferPrivateOwned" : "transferPrivate")
                     : isShieldedTab ? (own ? "transferShieldedOwned" : "transferShielded")
                     : "transferDeshielded"
            return { slot: slot, args: [fromId, to, amount] }
        }

        function clearTo() {
            ownTo = ""
            ownToName = ""
            toField.readOnly = false
            toField.text = ""
        }
        function pickOwn(accountId, name) {
            ownTo = accountId
            ownToName = name
            toField.text = name + "  ·  " + Format.shortenMiddle(Base58.encode(accountId))
            toField.readOnly = true
        }

        // Private and shielded transfers to someone else are made out to their keys:
        // {nullifier_public_key, viewing_public_key}, as Copy keys on an account gives them.
        function isValidKeysJson(text) {
            var trimmed = (text || "").trim()
            if (trimmed.length === 0) return false
            var obj
            try {
                obj = JSON.parse(trimmed)
            } catch (e) {
                return false
            }
            return !!obj && typeof obj === "object" && !Array.isArray(obj)
                && typeof obj.nullifier_public_key === "string" && obj.nullifier_public_key.length > 0
                && typeof obj.viewing_public_key === "string" && obj.viewing_public_key.length > 0
        }
    }

    // The recipient kind changes with the type, and a picked account may now be the sender.
    Connections {
        target: transferTypeBar
        function onCurrentIndexChanged() { d.clearTo() }
    }
    Connections {
        target: fromCombo
        function onCurrentValueChanged() { if (d.ownTo === fromCombo.currentValue) d.clearTo() }
    }

    // Estimate again a moment after the form stops changing.
    function scheduleEstimate() {
        // During a send the fee shown is the one it pays; a balance refresh mustn't clear it.
        // Pricing again starts when the send is done (onTransferPendingChanged).
        if (root.transferPending) return
        d.estimate = null
        d.estimateError = ""
        d.estimateCode = 0
        d.estimating = d.currentRequest() !== null && !!root.estimateFee
        estimateTimer.restart()
    }
    Timer { id: estimateTimer; interval: 700; onTriggered: root.runEstimate() }
    Connections { target: transferTypeBar; function onCurrentIndexChanged() { root.scheduleEstimate() } }
    Connections { target: fromCombo; function onCurrentValueChanged() { root.scheduleEstimate() } }
    Connections { target: d; function onOwnToChanged() { root.scheduleEstimate() } function onTierChanged() { root.scheduleEstimate() } }
    onTransferPendingChanged: {
        if (transferPending) { pendingSeconds = 0; return }
        // The result is applied right after the pending flag drops: read it once it's in.
        if (d.awaitingResult) Qt.callLater(root.finishSend)
        scheduleEstimate()
    }

    // After a send from this form: a sent transfer clears the amount, so the next one starts
    // fresh; a failed one keeps it, to fix and retry.
    function finishSend() {
        d.awaitingResult = false
        if (root.lastSendSucceeded) amountField.text = ""
    }

    // quiet: a refresh of a fee already shown (the timer, the refresh button): the numbers
    // stay up and Send stays usable until the new ones arrive.
    function runEstimate(quiet) {
        var req = d.currentRequest()
        if (!req || !root.estimateFee || root.transferPending) {
            d.estimating = false
            d.refreshing = false
            return
        }
        var key = JSON.stringify([req.slot, req.args, d.feeParamsJson()])
        if (quiet && d.estimate !== null) d.refreshing = true
        else d.estimating = true
        var finish = function (res) {
            var now = d.currentRequest()
            if (!now || JSON.stringify([now.slot, now.args, d.feeParamsJson()]) !== key) return   // the form moved on
            d.estimating = false
            d.refreshing = false
            d.estimate = res.ok ? res.report : null
            d.estimateError = res.ok ? "" : (res.error || "")
            d.estimateCode = res.ok ? 0 : (res.code || -1)
        }
        if (d.tier === "fast") {
            // Fast tips about the Market fee: price Market first.
            root.estimateFee(req.slot, req.args, "", function (m) {
                if (m.ok && m.report && m.report.dry_run)
                    d.marketFee = String(m.report.dry_run.fee_at_head || "")
                key = JSON.stringify([req.slot, req.args, d.feeParamsJson()])   // now with the tip
                root.estimateFee(req.slot, req.args, d.feeParamsJson(), finish)
            })
        } else {
            root.estimateFee(req.slot, req.args, d.feeParamsJson(), finish)
        }
    }

    // Fees move with every block: refresh what is shown, like other wallets do.
    Timer {
        id: feeRefreshTimer
        interval: 15000
        repeat: true
        running: !!root.estimateFee && d.estimate !== null && !d.estimating && !d.refreshing
                 && !root.transferPending && root.visible
        onTriggered: root.runEstimate(true)
    }

    // A sequencer revert reason, short: no rule-engine prefix, no repeated clause, account ids
    // shortened, and the common ones in plain words.
    function plainRevert(reason) {
        var r = String(reason || "")
        if (/holds less than the transferred amount/.test(r))
            return qsTr("the account holds less than the amount.")
        r = r.replace(/^Program violated execution rules:\s*/, "")
        var seen = {}, parts = []
        r.split(/:\s+/).forEach(function (p) {
            if (p.length > 0 && !seen[p]) { seen[p] = true; parts.push(p) }
        })
        r = parts.join(": ")
        r = r.replace(/[1-9A-HJ-NP-Za-km-z]{32,}|[0-9a-fA-F]{40,}/g, function (id) {
            return Format.shortenMiddle(id, 6, 4)
        })
        return r.length > 160 ? r.slice(0, 157) + "…" : r
    }

    // Max: everything but what the fee holds, priced for this recipient and fee choice.
    function fillMax() {
        var balance = d.balanceLepta
        var req = d.currentRequest("0.000000001")
        if (!req) {
            d.estimateError = qsTr("Choose who it goes to first: the fee depends on it.")
            return
        }
        d.estimating = true
        root.estimateFee(req.slot, req.args, d.feeParamsJson(), function (res) {
            d.estimating = false
            var f = res.ok && res.report ? res.report.fee : null
            if (!f) { d.estimateError = res.error || ""; return }
            var held = String((f.kind === "public" ? f.max_fee : f.reserve) || "")
            var max = Units.subLepta(balance, held)
            if (!max || max === "0") {
                d.estimateError = qsTr("Not enough to cover the fee.")
                return
            }
            amountField.text = Units.canonical(max).replace(".", Qt.locale().decimalPoint)
        })
    }

    // As tall as its content, so what follows it on the page (the result notice) sits right
    // under the Send button.
    implicitHeight: sendColumn.implicitHeight

    ColumnLayout {
        id: sendColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Theme.spacing.medium

        // Transfer type toggle — pill-shaped, so this secondary row reads as a
        // level below the underlined section bar above it.
        PillTabBar {
            id: transferTypeBar
            Layout.fillWidth: true
            spacing: Theme.spacing.small
            currentIndex: 0

            // While a send runs, the other types are greyed out and can't be picked: the form
            // stays on the send in flight (lez_core is busy with it and couldn't price another).
            PillTabButton { text: qsTr("Public"); enabled: !root.transferPending || transferTypeBar.currentIndex === 0 }
            PillTabButton { text: qsTr("Private"); enabled: !root.transferPending || transferTypeBar.currentIndex === 1 }
            PillTabButton { text: qsTr("Shielded"); enabled: !root.transferPending || transferTypeBar.currentIndex === 2 }
            PillTabButton { text: qsTr("Deshielded"); enabled: !root.transferPending || transferTypeBar.currentIndex === 3 }
        }

        // What the chosen type does, so the four read as a lesson as well as a choice.
        LogosText {
            objectName: "lezSendTypeDescription"
            Layout.fillWidth: true
            Layout.bottomMargin: Theme.spacing.medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: d.descriptions[Math.max(0, transferTypeBar.currentIndex)]
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
        }

        // From: your accounts of the type's sending kind, or an ID typed in when there are none.
        FieldBlock {
            // Locked to the send in flight while it runs.
            enabled: !root.transferPending
            label: qsTr("From")
            labelPixelSize: transferTypeBar.font.pixelSize

            LogosTextField {
                id: manualFromField
                Layout.fillWidth: true
                placeholderText: qsTr("Paste or type from account ID")
                visible: root.fromFilterCount === 0
                Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset
            }

            AccountComboBox {
                id: fromCombo
                objectName: "lezSendFrom"
                Layout.fillWidth: true
                model: d.fromPrivate ? root.privateAccountModel : root.publicAccountModel
                visible: root.fromFilterCount > 0
            }
        }

        // To: paste someone's address (or keys), or pick one of your own accounts. Either way
        // one recipient, cleared with the round x.
        FieldBlock {
            // Locked to the send in flight while it runs.
            enabled: !root.transferPending
            label: qsTr("To")
            labelPixelSize: transferTypeBar.font.pixelSize

            // The field and My accounts side by side; stacked when there isn't room for both.
            GridLayout {
                id: toRow
                Layout.fillWidth: true
                columns: width < 380 ? 1 : 2
                columnSpacing: Theme.spacing.small
                rowSpacing: Theme.spacing.small

                LogosTextField {
                    id: toField
                    objectName: "lezSendTo"
                    Layout.fillWidth: true
                    onTextChanged: root.scheduleEstimate()
                    rightPadding: clearTo.visible ? clearTo.width + 16 : 12
                    placeholderText: d.toPrivate ? qsTr("Recipient's keys")
                                                 : qsTr("Recipient's address")
                    Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset

                    // The round x: back to an empty field.
                    Rectangle {
                        id: clearTo
                        objectName: "lezSendToClear"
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
                        TapHandler { onTapped: d.clearTo() }
                    }
                }

                LogosButton {
                    id: myAccountsButton
                    objectName: "lezSendMyAccounts"
                    Layout.fillWidth: toRow.columns === 1
                    text: qsTr("My accounts")
                    enabled: ownList.count > 0
                    onClicked: ownPopup.open()
                }
            }

            LogosText {
                Layout.fillWidth: true
                visible: d.toPrivate && d.ownTo.length === 0 && d.typed.length > 0 && !d.toValid
                text: qsTr("Paste the recipient's keys, as Copy keys on their private account gives "
                           + "them. A private account's address can't be paid.")
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.error
                wrapMode: Text.WordWrap
            }

            // Your accounts that can receive this type, without the one sending.
            Popup {
                id: ownPopup
                // Under the field and its button, as wide as both.
                parent: toRow
                y: toRow.height + 4
                width: toRow.width
                padding: 4
                background: Rectangle {
                    radius: 6
                    color: Theme.palette.backgroundSecondary
                    border.color: Theme.palette.border
                }
                contentItem: ListView {
                    id: ownList
                    implicitHeight: Math.min(contentHeight, 300)
                    clip: true
                    model: d.toPrivate ? root.privateAccountModel : root.publicAccountModel
                    delegate: ItemDelegate {
                        id: ownOption
                        required property var model
                        readonly property bool isSender: model.accountId === d.fromId
                        width: ListView.view.width
                        visible: !isSender
                        height: isSender ? 0 : implicitHeight
                        leftPadding: Theme.spacing.medium
                        rightPadding: Theme.spacing.medium
                        background: Rectangle {
                            color: ownOption.hovered ? Theme.palette.backgroundTertiary : "transparent"
                            radius: 4
                        }
                        contentItem: RowLayout {
                            spacing: Theme.spacing.small
                            LogosText {
                                text: fromCombo.nameFor(ownOption.model.name, ownOption.model.accountId)
                                textFormat: Text.PlainText
                            }
                            LogosText {
                                text: Format.shortenMiddle(Base58.encode(ownOption.model.accountId || ""))
                                color: Theme.palette.textSecondary
                                font.family: Theme.typography.mono
                                font.pixelSize: Theme.typography.secondaryText
                            }
                            Item { Layout.fillWidth: true }
                            LogosText {
                                text: ownOption.model.balance ? Units.format(ownOption.model.balance) : "—"
                                color: Theme.palette.primary
                                font.pixelSize: Theme.typography.secondaryText
                            }
                        }
                        onClicked: {
                            d.pickOwn(ownOption.model.accountId,
                                      fromCombo.nameFor(ownOption.model.name, ownOption.model.accountId))
                            ownPopup.close()
                        }
                    }
                }
            }
        }

        // Amount, with the token named inside the field and what the sender has under it.
        FieldBlock {
            // Locked to the send in flight while it runs.
            enabled: !root.transferPending
            label: qsTr("Amount")
            labelPixelSize: transferTypeBar.font.pixelSize

            LogosTextField {
                id: amountField
                objectName: "lezSendAmount"
                Layout.fillWidth: true
                rightPadding: unitLabel.implicitWidth + 24
                // Follows the locale too: the validator refuses the other
                // separator, so a hardcoded "0.00" would show an example the
                // field will not accept wherever ',' is the decimal point.
                placeholderText: "0" + Qt.locale().decimalPoint + "00"
                validator: RegularExpressionValidator { regularExpression: Units.inputRegExp() }
                Component.onCompleted: backgroundItem.color = Theme.palette.backgroundInset
                onTextChanged: root.scheduleEstimate()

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
                objectName: "lezSendAvailable"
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
                Item { Layout.fillWidth: true }
                LogosButton {
                    objectName: "lezSendMax"
                    visible: !!root.estimateFee
                    enabled: !root.transferPending && !d.estimating
                    compact: true
                    text: qsTr("Max")
                    onClicked: root.fillMax()
                }
            }
        }

        // The fee: a choice like the Ethereum wallet's, then what this send costs, estimated by
        // a dry run as the form is filled in, and anything that would stop it.
        FieldBlock {
            // Locked to the send in flight while it runs.
            enabled: !root.transferPending
            objectName: "lezSendFeeBlock"
            label: qsTr("Network fee")
            labelPixelSize: transferTypeBar.font.pixelSize
            visible: !!root.estimateFee

            RowLayout {
                spacing: Theme.spacing.large
                Repeater {
                    model: [["low", qsTr("Low")], ["market", qsTr("Market")], ["fast", qsTr("Fast")]]
                    LogosRadioButton {
                        objectName: "lezFeeTier_" + modelData[0]
                        text: modelData[1]
                        checked: d.tier === modelData[0]
                        onClicked: d.tier = modelData[0]
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacing.small
                LogosText {
                    objectName: "lezSendFeeLine"
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: d.estimating ? qsTr("Estimating…")
                        : d.feeLepta.length > 0 ? qsTr("≈ %1").arg(Units.format(d.feeLepta))
                        : root.transferPending ? qsTr("Worked out again once this send is done.")
                        : d.sendEnabled ? "" : qsTr("Shown once To and Amount are filled in.")
                    visible: text.length > 0
                    color: d.feeLepta.length > 0 && !d.estimating && !d.refreshing ? Theme.palette.text
                                                                                   : Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosIconButton {
                    objectName: "lezFeeRefresh"
                    visible: d.feeLepta.length > 0 || d.estimateError.length > 0
                    enabled: !d.estimating && !d.refreshing && !root.transferPending
                    flat: true; size: 24; iconSize: 13
                    iconSource: LogosIcons.refresh
                    onClicked: root.runEstimate(true)
                    LogosToolTip {
                        text: qsTr("Refresh the fee. It also updates every 15 seconds.")
                        visible: parent.hovered
                        delay: 400
                    }
                }
            }
            LogosText {
                objectName: "lezSendTotalLine"
                Layout.fillWidth: true
                visible: !d.estimating && d.totalLepta.length > 0 && !d.cantCover
                wrapMode: Text.WordWrap
                text: d.balanceAfter.length > 0
                      ? qsTr("Total ≈ %1 · Balance after ≈ %2").arg(Units.format(d.totalLepta)).arg(Units.format(d.balanceAfter))
                      : qsTr("Total ≈ %1").arg(Units.format(d.totalLepta))
                color: Theme.palette.textSecondary
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosText {
                objectName: "lezSendHeldLine"
                Layout.fillWidth: true
                visible: !d.estimating && d.heldLepta.length > 0 && d.feeLepta.length > 0
                         && Units.compareLepta(d.heldLepta, d.feeLepta) > 0
                wrapMode: Text.WordWrap
                text: qsTr("Up to %1 is held while it's sent; what isn't used comes back.").arg(Units.format(d.heldLepta))
                      + (d.publicFee ? "" : " " + qsTr("Unused amounts under 0.001 go to the block producer."))
                color: Theme.palette.textTertiary
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosText {
                objectName: "lezSendTierHint"
                Layout.fillWidth: true
                visible: d.tier !== "market"
                wrapMode: Text.WordWrap
                text: d.tier === "low"
                      ? qsTr("Low holds less, but the send fails if fees climb fast before it's in a block.")
                      : qsTr("Fast tips the block producer about the fee again, to go first when blocks are full.")
                color: Theme.palette.textTertiary
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosText {
                objectName: "lezSendPrivateCost"
                Layout.fillWidth: true
                visible: !d.isPublicTab
                wrapMode: Text.WordWrap
                text: qsTr("Private sends carry a proof, so they cost more than public ones.")
                color: Theme.palette.textTertiary
                font.pixelSize: Theme.typography.secondaryText
            }
            LogosText {
                objectName: "lezSendFeeProblem"
                Layout.fillWidth: true
                visible: text.length > 0 && !d.estimating
                wrapMode: Text.WordWrap
                // Ours first, in plain words; the sequencer's own reason only when we have none.
                text: d.cantCover
                      ? (d.sendableLepta.length > 0 && d.sendableLepta !== "0"
                         ? qsTr("Not enough for this amount plus the fee. You can send up to %1.").arg(Units.format(d.sendableLepta))
                         : qsTr("Not enough to cover the fee."))
                    : d.maxFeeTooLow ? qsTr("Pay at most is below the least the sequencer accepts (%1).").arg(Units.format(d.leastMaxFee))
                    : d.revertReason.length > 0 ? qsTr("This send would fail: %1").arg(root.plainRevert(d.revertReason))
                    : d.estimateError
                color: Theme.palette.error
                font.pixelSize: Theme.typography.secondaryText
            }

            LogosButton {
                objectName: "lezFeeAdvancedToggle"
                Layout.alignment: Qt.AlignLeft
                compact: true
                text: d.showAdvanced ? qsTr("Advanced ▾") : qsTr("Advanced ▸")
                onClicked: d.showAdvanced = !d.showAdvanced
            }

            // The fee's parameters, in plain words; empty keeps what the choice above sets.
            // The placeholders show what the estimate used.
            GridLayout {
                objectName: "lezFeeAdvanced"
                Layout.fillWidth: true
                visible: d.showAdvanced
                columns: 2
                columnSpacing: Theme.spacing.medium
                rowSpacing: Theme.spacing.small

                LogosText {
                    visible: d.isPublicTab
                    text: qsTr("Gas limit")
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosTextField {
                    id: advGasLimitField
                    objectName: "lezFeeGasLimit"
                    visible: d.isPublicTab
                    Layout.fillWidth: true
                    placeholderText: d.fee && d.fee.gas_limit !== undefined ? String(d.fee.gas_limit) : ""
                    validator: RegularExpressionValidator { regularExpression: /^[0-9]*$/ }
                    onTextChanged: root.scheduleEstimate()
                }

                LogosText {
                    visible: d.isPublicTab
                    text: qsTr("Pay at most (%1)").arg(Units.SYMBOL)
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosTextField {
                    id: advMaxFeeField
                    objectName: "lezFeeMaxFee"
                    visible: d.isPublicTab
                    Layout.fillWidth: true
                    placeholderText: d.fee && d.fee.max_fee ? Units.formatPlain(String(d.fee.max_fee)) : ""
                    validator: RegularExpressionValidator { regularExpression: Units.inputRegExp() }
                    onTextChanged: root.scheduleEstimate()
                }

                LogosText {
                    text: qsTr("Tip to the block producer (%1)").arg(Units.SYMBOL)
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosTextField {
                    id: advTipField
                    objectName: "lezFeeTip"
                    Layout.fillWidth: true
                    placeholderText: d.fee && d.fee.tip !== undefined ? Units.formatPlain(String(d.fee.tip)) : ""
                    validator: RegularExpressionValidator { regularExpression: Units.inputRegExp() }
                    onTextChanged: root.scheduleEstimate()
                }

                LogosText {
                    text: qsTr("Cover fee rises for (blocks)")
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
                LogosTextField {
                    id: advHeadroomField
                    objectName: "lezFeeHeadroom"
                    Layout.fillWidth: true
                    placeholderText: d.dryRun && d.dryRun.headroom_blocks !== undefined ? String(d.dryRun.headroom_blocks) : ""
                    validator: RegularExpressionValidator { regularExpression: /^[0-9]*$/ }
                    onTextChanged: root.scheduleEstimate()
                }

                LogosText {
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    visible: d.leastMaxFee.length > 0
                    wrapMode: Text.WordWrap
                    text: qsTr("The sequencer accepts at least %1 as Pay at most.").arg(Units.format(d.leastMaxFee))
                    color: Theme.palette.textTertiary
                    font.pixelSize: Theme.typography.secondaryText
                }
            }
        }

        LogosButton {
            objectName: "lezSendButton"
            Layout.fillWidth: true
            // Off and saying so from the press until there is a result to show.
            text: !root.transferPending ? qsTr("Send")
                  : root.transferProving
                    // Shorter on a narrow window, so the clock isn't cut off.
                    // Measured 3:25 and 5:44 on the same machine (2026-12-04): no promise of a
                    // range, the clock shows it's moving.
                    ? (width < 420 ? qsTr("Generating proof… %1")
                                   : qsTr("Generating proof… %1. It can take several minutes."))
                      .arg(root.clock(root.pendingSeconds))
                    : qsTr("Sending…")
            font.pixelSize: Theme.typography.secondaryText
            // Off until the fee is calculated, and while it shows a problem.
            enabled: d.sendEnabled && d.feeReady && !d.blocked
            // Primary once the form is filled in and the estimate is clean.
            variant: d.valid ? LogosButton.Variant.Primary : LogosButton.Variant.Secondary
            onClicked: {
                var req = d.currentRequest()
                if (!req) return
                d.awaitingResult = true
                var fromId = req.args[0]
                var to = req.args[1]
                var amount = req.args[2]
                var own = d.ownTo.length > 0
                if (d.isPublicTab)
                    root.transferPublicRequested(fromId, to, amount)
                else if (d.isPrivateTab)
                    own ? root.transferPrivateOwnedRequested(fromId, to, amount)
                        : root.transferPrivateRequested(fromId, to, amount)
                else if (d.isShieldedTab)
                    own ? root.transferShieldedOwnedRequested(fromId, to, amount)
                        : root.transferShieldedRequested(fromId, to, amount)
                else if (d.isDeshieldedTab)
                    root.transferDeshieldedRequested(fromId, to, amount)
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
