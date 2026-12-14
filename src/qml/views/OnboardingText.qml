pragma Singleton

import QtQuick

import Logos.Theme

QtObject {
    // Step heading, e.g. "How do you want to start?".
    readonly property int stepHeading: 18
    // Sub-hint under a field: the design system's smallest text size.
    readonly property int fieldHint: Theme.typography.secondaryText
}
