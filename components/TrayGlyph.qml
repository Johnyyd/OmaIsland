import QtQuick
import QtQuick.Effects

Item {
  id: trayGlyph
  required property Item host
  required property var icon
  readonly property bool symbolic: host.trayIconSymbolic(icon)
  Image {
    id: trayGlyphImage
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    sourceSize.width: 28
    sourceSize.height: 28
    source: String(trayGlyph.icon || "")
    visible: !trayGlyph.symbolic
    layer.enabled: trayGlyph.symbolic
  }
  Rectangle {
    anchors.fill: trayGlyphImage
    color: host.fg
    visible: trayGlyph.symbolic
    layer.enabled: trayGlyph.symbolic
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: trayGlyphImage
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }
}
