.pragma library

// The Explorer's status in words: the one mapping from the backend's codes (explorerSyncStatus,
// explorerSource; values documented in LEZWalletBackend.rep) to what the header chip and the
// Explorer's status bar say, so the two never word the same state differently.

var State = {
    Waiting: 0, Unavailable: 1, Starting: 2, Syncing: 3, UpToDate: 4,
    Stalled: 5, Stopped: 6, StartFailed: 7, Error: 8, Unreachable: 9
}
var Source = { Waiting: 0, Node: 1, Indexer: 2, Unavailable: 3 }
var Node = { Unchecked: 0, Answering: 1, NotRunning: 2, AppNotOpen: 3, OtherNetwork: 4, CatchingUp: 5 }

// Where the Explorer reads from, in words.
function sourceText(source) {
    switch (source) {
    case Source.Node: return qsTr("your node")
    case Source.Indexer: return qsTr("the network's indexer")
    case Source.Unavailable: return qsTr("not available")
    default: return qsTr("waiting for the network")
    }
}

// Why the follower didn't start (startError), in words; the button names are the Settings form's.
function startErrorText(code) {
    switch (code) {
    case -1: return qsTr("Its store couldn't be set up from the saved config. In Settings, press Reset to default, then Save & restart.")
    case -2: return qsTr("The saved config isn't valid for this LEZ version. In Settings, press Reset to default, then Save & restart.")
    case -3: return qsTr("The wallet module isn't ready yet. The Explorer tries again on its own.")
    case 3: return qsTr("The config has an unknown or invalid field.")
    case 4: return qsTr("Its store may be in use by another app, or the Blockchain node can't be reached.")
    case 14: return qsTr("A previous start is still waiting for the node. The Explorer tries again on its own.")
    default: return qsTr("It didn't start (error %1).").arg(code)
    }
}

// status: explorerSyncStatus; source: explorerSource; height: explorerChainHeight;
// network: the network's name. Returns:
//   chip     the header chip's words after "Explorer · "
//   title    the status bar's title ("" for none)
//   line     the status bar's sentence
//   tone     "ok", "busy" or "error"
//   nodeOffline  the follower's node isn't answering: offer the Blockchain app
//   readable the chain can be read (search is on)
//   empty    the Home page's empty list: no reason of its own (the status bar has it), so
//            the two never disagree
function describe(status, source, height, network) {
    const s = status || {}
    const state = s.state === undefined ? State.Waiting : Number(s.state)
    const target = Number(s.targetSlot || 0)
    const percent = target > 0 ? Math.min(99, Math.floor(100 * Number(s.replayedSlot || 0) / target)) : 0
    const block = Number(height || 0)
    const node = source === Source.Node ? Number(s.node || 0) : Node.Unchecked
    // The Blockchain app's node is off, or the app isn't open: the dialog offers to open it.
    const nodeOffline = (node === Node.NotRunning || node === Node.AppNotOpen) && state !== State.UpToDate
    const r = { chip: "", title: "", line: "", tone: "busy", nodeOffline: nodeOffline,
                readable: state === State.Syncing || state === State.UpToDate || state === State.Stalled,
                empty: qsTr("No blocks to show.") }

    if (nodeOffline && node === Node.AppNotOpen) {
        r.chip = qsTr("Node offline")
        r.title = qsTr("The Blockchain app isn't open")
        r.line = qsTr("The Explorer reads the chain through the Blockchain app's node. Open the Blockchain app and start its node: the Explorer picks it up on its own.")
        r.tone = "error"
        return r
    }
    if (nodeOffline) {
        r.chip = qsTr("Node offline")
        r.title = qsTr("The Blockchain node isn't running")
        r.line = qsTr("The Explorer reads the chain through the Blockchain node on this computer. Start it in the Blockchain app: the Explorer picks it up on its own.")
        r.tone = "error"
        return r
    }
    // The follower waits: started or asked now, it would hold the wallet's calls too.
    if (node === Node.CatchingUp) {
        r.chip = qsTr("Node catching up")
        r.title = qsTr("The Blockchain node is catching up")
        r.line = qsTr("The Explorer reads the chain once the node is online. Its progress is in the Blockchain app.")
        r.readable = false
        return r
    }
    if (node === Node.OtherNetwork) {
        r.chip = qsTr("Other network")
        r.title = qsTr("Your Blockchain node is on another network")
        r.line = qsTr("The Blockchain app's node is on chain %1; this wallet is on %2, so the Explorer can't read it. Switch the node's network in the Blockchain app.")
                 .arg(String(s.nodeChainId || "")).arg(network)
        r.tone = "error"
        return r
    }
    // Waiting, Starting and Syncing: no blocks yet, and none missing. Through your node the
    // list fills only once it has caught up.
    const reading = qsTr("Blocks appear here once the Explorer has caught up with the chain. The first time takes a few minutes.")
    switch (state) {
    case State.Waiting:
        r.chip = qsTr("Waiting")
        r.line = qsTr("Waiting for the wallet's network.")
        r.empty = reading
        break
    case State.Unavailable:
        r.chip = qsTr("Not available")
        r.line = qsTr("The Explorer isn't available for %1 yet: it needs the network's channel, which you can set in Settings.").arg(network)
        break
    case State.Starting:
        r.chip = qsTr("Starting")
        r.line = qsTr("Starting the Explorer…")
        r.empty = reading
        break
    case State.Syncing:
        r.chip = target > 0 ? qsTr("Syncing %1%").arg(percent) : qsTr("Syncing")
        r.line = target > 0 ? qsTr("Syncing with the chain · %1%").arg(percent)
               : block > 0 ? qsTr("Syncing with the chain · block %1").arg(block)
               : qsTr("Syncing with the chain")
        r.empty = reading
        break
    case State.UpToDate:
        r.chip = qsTr("Up to date")
        r.line = block > 0 ? qsTr("Up to date · block %1").arg(block) : qsTr("Up to date · no blocks yet")
        r.tone = "ok"
        // With a height, the blocks are on their way: "yet" would be wrong.
        r.empty = block > 0 ? qsTr("No blocks to show.") : qsTr("No blocks yet.")
        break
    case State.Stalled:
        r.chip = qsTr("Stalled")
        r.line = block > 0 ? qsTr("Stalled at block %1. Blocks up to there can still be browsed.").arg(block)
                           : qsTr("Stalled. The blocks read so far can still be browsed.")
        r.tone = "error"
        break
    case State.Stopped:
        r.chip = qsTr("Not running")
        r.line = qsTr("The Explorer isn't running.")
        r.tone = "error"
        break
    case State.StartFailed:
        r.chip = qsTr("Not running")
        r.title = qsTr("The Explorer didn't start")
        r.line = startErrorText(Number(s.startError || 0))
        r.tone = "error"
        break
    case State.Unreachable:
        r.chip = qsTr("Not answering")
        r.line = qsTr("%1's indexer isn't answering. The Explorer tries again on its own.").arg(network)
        r.tone = "error"
        break
    default:
        r.chip = qsTr("Error")
        r.line = qsTr("The Explorer's status can't be read.")
        r.tone = "error"
        break
    }
    return r
}

// A settings answer (explorerSettingsAnswered) in words: { text, isError }.
function settingsReplyText(action, code, detail) {
    if (action === "reset_cache") {
        switch (code) {
        case "restarted": return { text: qsTr("Cache deleted. The Explorer is reading the chain again…"), isError: false }
        case "deleted": return { text: qsTr("Cache deleted."), isError: false }
        case "node_catching_up": return { text: qsTr("The Blockchain node is catching up. Delete the cache once it's online."), isError: true }
        case "no_config": return { text: qsTr("Save a config before deleting the cache."), isError: true }
        case "reset_failed": return { text: qsTr("Couldn't delete the cache (error %1).").arg(detail), isError: true }
        case "start_failed": return { text: qsTr("Cache deleted, but the Explorer didn't start. %1").arg(startErrorText(Number(detail))), isError: true }
        }
    } else {
        switch (code) {
        case "started": return { text: qsTr("Saved. The Explorer is restarting…"), isError: false }
        case "saved": return { text: qsTr("Saved. The Explorer uses it on networks it reads through your node."), isError: false }
        case "node_catching_up": return { text: qsTr("Saved. The Explorer restarts with it once the Blockchain node is online."), isError: false }
        case "empty": return { text: qsTr("The config is empty."), isError: true }
        case "bad_json": return { text: qsTr("That isn't valid JSON (near character %1).").arg(detail), isError: true }
        case "write_failed": return { text: qsTr("Couldn't save the config."), isError: true }
        case "start_failed": return { text: qsTr("Saved, but the Explorer didn't start. %1").arg(startErrorText(Number(detail))), isError: true }
        }
    }
    return { text: qsTr("Something went wrong (%1).").arg(code), isError: true }
}
