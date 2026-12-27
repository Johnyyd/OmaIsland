import QtQuick

Flickable {
  id: listFlick
  required property Item host
  contentWidth: width
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  flickableDirection: Flickable.VerticalFlick
  interactive: contentHeight > height
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    orientation: Qt.Vertical
    enabled: listFlick.contentHeight > listFlick.height
      && !host.settingsContextOpen && !host.wifiPromptOpen
    onWheel: function(event) {
      var step = event.pixelDelta && event.pixelDelta.y !== 0
        ? event.pixelDelta.y : event.angleDelta.y * 0.5
      if (step === 0) return
      event.accepted = true
      var maxY = Math.max(0, listFlick.contentHeight - listFlick.height)
      var nextY = Math.max(0, Math.min(maxY, listFlick.contentY - step))
      if (nextY === listFlick.contentY) return
      if (listFlick.moving) listFlick.cancelFlick()
      listFlick.contentY = nextY
    }
  }
}
