import QtQuick
Item { id: host; property url source; property bool active: false; property var props: ({}); property var item: null; onActiveChanged: { if(active)load() }
  Component.onCompleted: { if(active)load() }
  function load() { if(item)return;var c=Qt.createComponent(source,Component.PreferSynchronous);if(c.status!==Component.Ready){console.log("LAZYERR",c.errorString());return}item=c.createObject(host,props);
  c.destroy();if(item)item.anchors.fill=host } }
