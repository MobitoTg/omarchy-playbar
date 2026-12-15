import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Ui
import qs.Commons
import qs.Commons as Commons

// Playbar: previous / play-pause / next and a scrolling title for any
// MPRIS player. Settings (all optional) in this widget's shell.json entry:
//   player       Only follow players whose bus name, identity or desktop entry
//                contains this text (case-insensitive), e.g. "spotify".
//   windowClass  Only follow the player that belongs to the window with this
//                Hyprland class (useful for a web app in its own browser
//                profile), and focus that window when the title is clicked.
//   maxWidth     Widest the title gets before it scrolls, in px (default 180).
BarWidget {
  id: root
  moduleName: "mbito.playbar"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string playerFilter: String(setting("player", "")).toLowerCase()
  readonly property string windowClass: String(setting("windowClass", ""))
  readonly property real maxLabelWidth: Number(setting("maxWidth", 180)) || 180

  // ---- choosing the player -------------------------------------------------

  // Browsers publish one MPRIS name per process: ...chromium.instance<pid>.
  function instancePid(p) {
    var m = /\.instance(\d+)$/.exec(String(p && p.dbusName || ""))
    return m ? Number(m[1]) : 0
  }
  function matchesFilter(p) {
    if (!root.playerFilter) return true
    var hay = [p.dbusName, p.identity, p.desktopEntry].join(" ").toLowerCase()
    return hay.indexOf(root.playerFilter) !== -1
  }

  // Pids of windows whose class is windowClass; refreshed only when that is set.
  property var classPids: []
  Process {
    id: clientsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        var pids = []
        try {
          var list = JSON.parse(text)
          for (var i = 0; i < list.length && i < 500; i++)
            if (list[i] && list[i].class === root.windowClass && Number(list[i].pid) > 0) pids.push(Number(list[i].pid))
        } catch (e) {}
        root.classPids = pids
      }
    }
  }
  Timer {
    interval: 5000; repeat: true; triggeredOnStart: true
    running: root.windowClass !== ""
    onTriggered: if (!clientsProc.running) clientsProc.running = true
  }

  readonly property var candidates: {
    var ps = Mpris.players ? Mpris.players.values : []
    var out = []
    for (var i = 0; i < ps.length; i++) {
      var p = ps[i]
      if (!p || !root.matchesFilter(p)) continue
      if (root.windowClass && root.classPids.indexOf(root.instancePid(p)) === -1) continue
      out.push(p)
    }
    return out
  }

  // A source picked in the popup wins; otherwise whatever is playing, then the
  // last one that played, then the first with a track.
  property string pinnedName: ""
  property string lastPlayingName: ""
  readonly property var activePlayer: {
    var c = root.candidates, i
    for (i = 0; i < c.length; i++) if (c[i].dbusName === root.pinnedName) return c[i]
    for (i = 0; i < c.length; i++) if (c[i].isPlaying) return c[i]
    for (i = 0; i < c.length; i++) if (c[i].dbusName === root.lastPlayingName) return c[i]
    for (i = 0; i < c.length; i++) if (c[i].trackTitle) return c[i]
    return c.length ? c[0] : null
  }
  onActivePlayerChanged: if (activePlayer && activePlayer.isPlaying) lastPlayingName = activePlayer.dbusName
  Connections {
    target: root.activePlayer
    ignoreUnknownSignals: true
    function onIsPlayingChanged() { if (root.activePlayer.isPlaying) root.lastPlayingName = root.activePlayer.dbusName }
  }

  readonly property bool hasMedia: activePlayer !== null && !!(activePlayer.trackTitle || activePlayer.trackArtist)
  readonly property bool isPlaying: !!activePlayer && !!activePlayer.isPlaying
  readonly property string playIcon: isPlaying ? "󰏤" : "󰐊"
  readonly property string title: activePlayer ? (activePlayer.trackTitle || "") : ""
  readonly property string artist: activePlayer ? (activePlayer.trackArtist || "") : ""

  // ---- actions ----------------------------------------------------------------

  property bool popupOpen: false
  function close() { popupOpen = false }

  function act(action) {
    var p = root.activePlayer
    if (!p) return
    if (action === "playPause") p.togglePlaying()
    else if (action === "next") p.next()
    else if (action === "previous") {
      // Like a stock player: past 3 s it restarts the track, otherwise it goes back one.
      if (p.canSeek && p.positionSupported && p.position > 3) p.position = 0
      else p.previous()
    }
  }

  // Bring the player's window forward: MPRIS Raise if it supports it, else find
  // its window (by windowClass, browser pid, or desktop entry) and focus it.
  Process {
    id: focusLookup
    command: ["hyprctl", "clients", "-j"]
    property var player: null
    stdout: StdioCollector {
      onStreamFinished: {
        var p = focusLookup.player, list = []
        try { list = JSON.parse(text) } catch (e) { return }
        var pid = root.instancePid(p)
        var entry = String(p && p.desktopEntry || "").toLowerCase()
        var best = ""
        for (var i = 0; i < list.length && i < 500; i++) {
          var w = list[i]
          if (!w || !/^0x[0-9a-fA-F]+$/.test(String(w.address))) continue
          var cls = String(w.class || "")
          if ((root.windowClass && cls === root.windowClass) || (pid && Number(w.pid) === pid)) { best = w.address; break }
          if (!best && entry && cls.toLowerCase() === entry) best = w.address
        }
        if (best) Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + best])
      }
    }
  }
  function openApp() {
    var p = root.activePlayer
    if (!p) return
    if (p.canRaise) { p.raise(); return }
    if (focusLookup.running) return
    focusLookup.player = p
    focusLookup.running = true
  }

  // The bar's slot sits over every widget and takes the press itself (for
  // drag-to-reorder); on a plain click it calls triggerPress on the registered
  // target under the pointer, falling back to the widget.
  readonly property bool interactive: activePlayer !== null
  function triggerPress(button) {
    if (!root.activePlayer) return
    if (button === Qt.MiddleButton) root.act("next")
    else if (button === Qt.RightButton) root.popupOpen = !root.popupOpen
    else root.openApp()
  }

  // ---- bar ---------------------------------------------------------------------

  visible: hasMedia
  implicitWidth: hasMedia ? row.implicitWidth + Style.space(14) : 0
  implicitHeight: barSize

  component TransportButton: Item {
    id: tb
    property string icon: ""
    property string action: ""
    property color tint: (root.bar?.barForeground ?? Commons.Color.popups.text)
    property var registeredBar: null
    readonly property bool interactive: root.activePlayer !== null
    implicitWidth: tbText.implicitWidth + Style.space(8)
    implicitHeight: root.barSize
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    function triggerPress(button) { if (button === Qt.LeftButton) root.act(tb.action) }
    function sync() {
      if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(tb)
      registeredBar = root.bar
      if (registeredBar && registeredBar.registerClickTarget) registeredBar.registerClickTarget(tb)
    }
    Connections { target: root; function onBarChanged() { tb.sync() } }
    Component.onCompleted: sync()
    Component.onDestruction: if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(tb)
    Text {
      id: tbText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: tb.icon
      color: tb.tint
      font.family: (root.bar?.fontFamily ?? Style.font.family)
      font.pixelSize: Style.font.body
      Behavior on color {
        enabled: !root.bar || root.bar?.foregroundAnimationEnabled
        ColorAnimation { duration: Style.duration(160) }
      }
    }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)
    // Media controls keep previous, play, next in every language.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    TransportButton { icon: "󰒮"; action: "previous"; visible: !root.bar?.vertical }

    TransportButton {
      id: glyph
      icon: root.playIcon
      action: "playPause"
      tint: root.isPlaying ? (root.bar?.barForeground ?? Commons.Color.popups.text) : Qt.darker(root.bar?.barForeground ?? Commons.Color.popups.text, 1.5)
    }

    TransportButton { icon: "󰒭"; action: "next"; visible: !root.bar?.vertical }

    Item {
      id: scrollClip
      width: Math.min(root.maxLabelWidth, labelText.implicitWidth)
      height: glyph.height
      clip: true
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.bar?.vertical && root.title !== ""

      Text {
        id: labelText
        textFormat: Text.PlainText
        text: root.title + (root.artist ? "  ·  " + root.artist : "")
        color: (root.bar?.barForeground ?? Commons.Color.popups.text)
        font.family: (root.bar?.fontFamily ?? Style.font.family)
        font.pixelSize: Style.font.body
        anchors.verticalCenter: parent.verticalCenter

        property bool needsScroll: implicitWidth > scrollClip.width

        // Each frame of the scroll redraws the bar, so it only runs while the
        // track is playing and the bar is on screen to show it.
        NumberAnimation on x {
          id: scrollAnim
          running: labelText.needsScroll && root.isPlaying && root.visible && !root.bar?.barHidden && !root.popupOpen && !root.bar?.vertical && !Style.reduceMotion
          onRunningChanged: if (!running) labelText.x = 0
          loops: Animation.Infinite
          duration: Style.duration(Math.max(6000, labelText.implicitWidth * 25))
          from: scrollClip.width
          to: -labelText.implicitWidth
          easing.type: Easing.Linear
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.activePlayer ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: function(mouse) { root.triggerPress(mouse.button) }
    onWheel: function(wheel) {
      if (!root.activePlayer) return
      if (wheel.angleDelta.y > 0) root.act("previous")
      else if (wheel.angleDelta.y < 0) root.act("next")
    }
    onEntered: if (root.bar) root.bar?.showTooltip(root, root.hasMedia ? (root.title + (root.artist ? " — " + root.artist : "")) : "")
    onExited: if (root.bar) root.bar?.hideTooltip(root)
  }

  // ---- popup -------------------------------------------------------------------

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    // A quiet border: the card sits under the bar, so it needs no accent edge.
    borderColor: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.12)
    contentWidth: popup.fittedContentWidth(Style.space(320))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(6)

      Row {
        spacing: Style.space(10)
        width: parent.width

        BorderSurface {
          width: Style.space(64)
          height: Style.space(64)
          radius: Style.spacing.labelGap
          color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
          // Same quiet edge as the card, so the tile doesn't outshine it.
          borderSpec: Border.flat(Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.12), 1)

          // Decode the art at the size it is drawn, not the size the player
          // serves it at. The popup is built on every monitor at startup.
          SizedImage {
            anchors.fill: parent
            anchors.margins: Style.space(2)
            crop: true
            // Only load art while the card is open, so a closed widget never
            // fetches artwork. Local files, https or inline data only.
            url: {
              if (!root.popupOpen) return ""
              const u = root.activePlayer && root.activePlayer.trackArtUrl ? String(root.activePlayer.trackArtUrl) : ""
              return /^(file|https|data):/i.test(u) ? u : ""
            }
            visible: url != ""
          }

          Text {
            anchors.centerIn: parent
            visible: !root.activePlayer || !root.activePlayer.trackArtUrl
            textFormat: Text.PlainText
            text: "󰝚"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.displayLarge
          }
        }

        Column {
          spacing: Style.space(4)
          width: parent.width - Style.space(74)

          Text {
            textFormat: Text.PlainText
            text: root.title || strings.t("nothingPlaying")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
            width: parent.width
          }

          Text {
            textFormat: Text.PlainText
            text: root.artist
            color: Qt.darker(Commons.Color.popups.text, 1.3)
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }

          Text {
            textFormat: Text.PlainText
            text: root.activePlayer && root.activePlayer.trackAlbum ? root.activePlayer.trackAlbum : ""
            color: Qt.darker(Commons.Color.popups.text, 1.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }
        }
      }

      Row {
        x: Style.space(74) - Style.spacing.controlPaddingX
        spacing: Style.space(6)
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        Button {
          iconText: "󰒮"
          foreground: Commons.Color.popups.text
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY
          enabled: root.activePlayer && root.activePlayer.canGoPrevious
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.act("previous")
        }

        Button {
          iconText: root.playIcon
          foreground: Commons.Color.popups.text
          horizontalPadding: Style.spacing.panelGap
          verticalPadding: Style.spacing.controlPaddingY
          iconSize: Style.font.iconLarge
          enabled: root.activePlayer && (root.activePlayer.canTogglePlaying || root.activePlayer.canPlay || root.activePlayer.canPause)
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.act("playPause")
        }

        Button {
          iconText: "󰒭"
          foreground: Commons.Color.popups.text
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY
          enabled: root.activePlayer && root.activePlayer.canGoNext
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.act("next")
        }
      }

      PanelSeparator {
        visible: root.candidates.length > 1
        foreground: Commons.Color.popups.text
      }

      // More than one player: pick which one the bar follows.
      Column {
        id: sourceList
        visible: root.candidates.length > 1
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.candidates

          BorderSurface {
            id: sourceRow
            required property var modelData

            readonly property var player: modelData
            readonly property bool selected: root.activePlayer === player
            readonly property string sourceTitle: player ? (player.trackTitle || player.identity || player.desktopEntry || strings.t("mediaSource")) : strings.t("mediaSource")
            readonly property string sourceDetail: player && player.trackArtist ? player.trackArtist : (player && player.identity ? player.identity : "")

            width: sourceList.width
            height: sourceInner.implicitHeight + Style.space(10)
            radius: Style.spacing.labelGap
            color: selected ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent"
            borderSpec: selected ? Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent) : Border.none()

            Row {
              id: sourceInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: sourceRow.borderLeft + Style.space(8)
              anchors.rightMargin: sourceRow.borderRight + Style.space(8)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: sourceRow.player && sourceRow.player.isPlaying ? "󰏤" : "󰐊"
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                width: Style.space(18)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
              }

              Column {
                width: parent.width - Style.space(26)
                spacing: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                  textFormat: Text.PlainText
                  text: sourceRow.sourceTitle
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  font.bold: sourceRow.selected
                  elide: Text.ElideRight
                  width: parent.width
                }

                Text {
                  textFormat: Text.PlainText
                  text: sourceRow.sourceDetail
                  color: Qt.darker(Commons.Color.popups.text, 1.5)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  width: parent.width
                  visible: text !== ""
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.pinnedName = sourceRow.player ? String(sourceRow.player.dbusName || "") : ""
            }
          }
        }
      }
    }
  }
}
