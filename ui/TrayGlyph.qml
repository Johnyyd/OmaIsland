import QtQuick
import QtQuick.Effects
import "."
Item { id: trayGlyph; required property var icon; readonly property bool symbolic: App.root?App.root.trayIconSymbolic(icon):false; Image { id: trayGlyphImage; anchors.fill: parent; fillMode: Image.PreserveAspectFit; sourceSize.width: 28
    sourceSize.height: 28; source: String(trayGlyph.icon||""); visible: !trayGlyph.symbolic; layer.enabled: trayGlyph.symbolic }
  Rectangle { anchors.fill: trayGlyphImage; color: Theme.fg; visible: trayGlyph.symbolic; layer.enabled: trayGlyph.symbolic; layer.effect: MultiEffect { maskEnabled: true; maskSource: trayGlyphImage; maskThresholdMin: .5; maskSpreadAtMin: 1 } } }
