import QtQuick
import qs.Commons

Text {
  required property Item host
  textFormat: Text.PlainText
  font.family: Style.font.family
  color: host.dim
  font.pixelSize: 12
}
