pragma Singleton
import QtQuick
import qs.Commons
import qs.Commons as Commons
QtObject { function lift(c, minL) { return Qt.hsla(c.hslHue,c.hslSaturation,Math.max(c.hslLightness,minL),1) }
  readonly property color fg: lift(Commons.Color.foreground,.88); readonly property color dim: lift(Commons.Color.muted,.7); readonly property color accent: lift(Commons.Color.accent,.62)
  readonly property color urgent: Commons.Color.urgent; readonly property color orange: "#ff9f0a"; readonly property color green: "#30d158"; readonly property color yellow: "#ffd60a"; readonly property color red: "#ff453a"
  readonly property color chip: Qt.rgba(fg.r,fg.g,fg.b,.12) }
