.pragma library

// Words and colours for a block's status and a transaction's type, as the Explorer's rows and
// pages show them in a LogosBadge. Colours come from the palette passed in (Theme.palette).

// Bedrock's view of a block: Finalized, Safe, or Pending (anything else reads as Pending).
function blockStatus(status) {
    return status === "Finalized" ? qsTr("Finalized")
         : status === "Safe" ? qsTr("Safe")
         : qsTr("Pending")
}
function blockStatusColor(status, palette) {
    return status === "Finalized" ? palette.success
         : status === "Safe" ? palette.warning
         : palette.textMuted
}

// A transaction's type: Public or PrivacyPreserving; another type is shown as it is named.
function txType(type) {
    return type === "PrivacyPreserving" ? qsTr("Privacy-preserving")
         : type === "Public" || !type ? qsTr("Public")
         : type
}
function txTypeColor(type, palette) {
    return type === "PrivacyPreserving" ? palette.primary : palette.textSecondary
}

// A block's transaction count, in words.
function txCount(n) {
    const count = Number(n) || 0
    return count === 1 ? qsTr("1 transaction") : qsTr("%1 transactions").arg(count)
}

// An account row's details line ({ programAccountId?, nonce? }): the program's account, both
// ends kept, and the nonce; "" when there are neither.
function accountDetails(account) {
    const parts = []
    const program = account.programAccountId ? String(account.programAccountId) : ""
    if (program.length > 0)
        parts.push(qsTr("Program %1").arg(program.length > 16 ? program.slice(0, 8) + "…" + program.slice(-6) : program))
    if (account.nonce !== undefined)
        parts.push(qsTr("Nonce %1").arg(account.nonce))
    return parts.join("  ·  ")
}
