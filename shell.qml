// dotring — a dotted focus ring for niri.
// Run with: qs -c dotring
import Quickshell
import QtQuick

ShellRoot {
    Variants {
        model: Quickshell.screens
        Ring { required property var modelData; screen: modelData }
    }
}
