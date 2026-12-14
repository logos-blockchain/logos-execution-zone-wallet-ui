import QtQuick
import Logos.Controls
import Logos.Theme

// An id, hash or key to read and copy: the design system's LogosCopyableText, with the value's
// middle elided to the width it gets, so both ends of a hash stay readable (LogosCopyableText
// clips a long value at its right edge). The copy button copies the whole value.
LogosCopyableText {
    id: root

    property string value: ""

    text: metrics.elidedText
    copyText: root.value
    showCopyButton: root.value.length > 0

    TextMetrics {
        id: metrics
        font.family: Theme.typography.publicSans
        font.pixelSize: Theme.typography.primaryText
        text: root.value
        elide: Text.ElideMiddle
        elideWidth: Math.max(0, root.availableWidth - (root.showCopyButton ? root.copyButtonItem.implicitWidth + Theme.spacing.small : 0))
    }
}
