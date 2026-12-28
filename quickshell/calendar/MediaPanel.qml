// Now-playing card of the dashboard (right of the calendar). Talks MPRIS, so
// it covers Spotify and browsers (YouTube in Zen/Firefox) alike. Picks the
// player that's playing, else Spotify, else the first one; with several
// players a switch button cycles through them (that choice sticks while the
// player exists).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs
import qs.sidebar

Rectangle {
    id: root

    property bool korean: false

    readonly property var players: Mpris.players.values
    property string pinned: ""
    readonly property var player: players.find(p => p.dbusName === pinned) ?? players.find(p => p.isPlaying) ?? players.find(p => isSpotify(p)) ?? players[0] ?? null

    function isSpotify(p) {
        return (p?.identity ?? "").toLowerCase().includes("spotify") || (p?.dbusName ?? "").includes("spotify");
    }

    function sourceIcon(p) {
        if (!p)
            return String.fromCodePoint(0xF075A); // music
        if (isSpotify(p))
            return String.fromCodePoint(0xF04C7); // spotify
        if ((p.trackTitle + p.metadata["xesam:url"]).toLowerCase().includes("youtube"))
            return String.fromCodePoint(0xF05C3); // youtube
        return String.fromCodePoint(0xF075A);
    }

    function cyclePlayer() {
        if (players.length < 2)
            return;
        const i = players.indexOf(player);
        pinned = players[(i + 1) % players.length].dbusName;
    }

    function time(secs) {
        secs = Math.max(0, Math.floor(secs));
        return `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, "0")}`;
    }

    implicitHeight: content.implicitHeight + 28
    radius: Theme.radius
    color: Theme.alpha(Theme.text, 0.05)
    border.width: 1
    border.color: Theme.alpha(Theme.text, 0.08)

    // MPRIS doesn't push position updates; poll while playing.
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && (root.player?.isPlaying ?? false)
        onTriggered: root.player.positionChanged()
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                implicitWidth: 76
                implicitHeight: 76
                radius: Theme.smallRadius
                color: Theme.alpha(Theme.text, 0.08)

                Image {
                    id: art
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(152, 152)
                }
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: root.sourceIcon(root.player)
                    font.family: Theme.iconFont
                    font.pixelSize: 34
                    color: Theme.overlay
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: root.sourceIcon(root.player)
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize
                        color: Theme.accent
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.player ? root.player.identity : (root.korean ? "미디어" : "Media")
                        elide: Text.ElideRight
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                        color: Theme.subtext
                    }
                    IconButton {
                        visible: root.players.length > 1
                        size: 22
                        icon: Theme.icon.swap
                        onClicked: root.cyclePlayer()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: root.player?.trackTitle || (root.korean ? "재생 중인 미디어 없음" : "Nothing playing")
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 1
                    font.weight: Font.DemiBold
                    color: root.player ? Theme.text : Theme.overlay
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.player?.trackArtist ?? ""
                    elide: Text.ElideRight
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    color: Theme.subtext
                }
            }
        }

        // Progress (click to seek where supported)
        ColumnLayout {
            Layout.fillWidth: true
            visible: (root.player?.lengthSupported ?? false) && root.player.length > 0
            spacing: 2

            Rectangle {
                id: bar
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color: Theme.alpha(Theme.text, 0.12)

                Rectangle {
                    width: parent.width * Math.min(1, (root.player?.position ?? 0) / Math.max(1, root.player?.length ?? 1))
                    height: parent.height
                    radius: 2
                    color: Theme.accent
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    enabled: root.player?.canSeek ?? false
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: mouse => root.player.position = Math.max(0, Math.min(1, (mouse.x - 6) / bar.width)) * root.player.length
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: root.time(root.player?.position ?? 0)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                    color: Theme.subtext
                }
                Item {
                    Layout.fillWidth: true
                }
                Text {
                    text: root.time(root.player?.length ?? 0)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                    color: Theme.subtext
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 14

            IconButton {
                size: 36
                enabled: root.player?.canGoPrevious ?? false
                icon: String.fromCodePoint(0xF04AE) // skip-previous
                onClicked: root.player.previous()
            }
            IconButton {
                size: 44
                filled: true
                enabled: root.player?.canTogglePlaying ?? false
                icon: (root.player?.isPlaying ?? false) ? String.fromCodePoint(0xF03E4) : String.fromCodePoint(0xF040A) // pause / play
                onClicked: root.player.togglePlaying()
            }
            IconButton {
                size: 36
                enabled: root.player?.canGoNext ?? false
                icon: String.fromCodePoint(0xF04AD) // skip-next
                onClicked: root.player.next()
            }
        }
    }
}
