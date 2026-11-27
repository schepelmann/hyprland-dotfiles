// Chat with Claude (via the Claude Code CLI, with web search) or Ollama.
// Commands: /clear, /model [name], /claude, /ollama
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs

ColumnLayout {
    id: root

    readonly property string systemPrompt: "You are a helpful assistant living in the sidebar of an Arch Linux desktop running Hyprland. " + "Keep answers concise and use Markdown. The user writes English, German and Korean; reply in the language of their message."

    function focusInput() {
        input.focusInput();
    }

    function clear() {
        llm.reset();
        messages.clear();
    }

    function note(text) {
        messages.append({
            role: "note",
            text: text,
            error: false
        });
    }

    function stop() {
        llm.cancel();
        const last = messages.count - 1;
        if (last >= 0 && messages.get(last).role === "assistant" && !messages.get(last).text)
            messages.set(last, {
                role: "note",
                text: "Stopped.",
                error: false
            });
    }

    function submit() {
        const text = input.text.trim();
        if (!text || llm.busy)
            return;
        input.text = "";
        bar.modelsOpen = false;

        if (text === "/clear")
            return clear();
        if (text === "/claude" || text === "/ollama")
            return bar.setBackend(text.slice(1));
        if (text.startsWith("/model")) {
            const name = text.slice(6).trim();
            if (!name)
                bar.modelsOpen = true;
            else if (bar.models.includes(name))
                bar.setModel(name);
            else
                note(`Unknown model "${name}". Available: ${bar.models.join(", ")}`);
            return;
        }

        messages.append({
            role: "user",
            text: text,
            error: false
        });
        messages.append({
            role: "assistant",
            text: "",
            error: false
        });
        llm.send(text);
    }

    spacing: 10

    BackendBar {
        id: bar
        prefix: "ai"
        Layout.fillWidth: true
        // Context lives in a different place per backend, so switching starts over.
        onBackendChanged: if (messages.count) {
            root.clear();
            root.note(`Switched to ${backend === "claude" ? "Claude" : "Ollama"} — new conversation.`);
        }
    }

    LlmStream {
        id: llm
        backend: bar.backend
        model: bar.model
        systemPrompt: root.systemPrompt
        conversation: true
        claudeTools: ["WebSearch", "WebFetch"]
        onOutputChanged: if (busy && messages.count)
            messages.setProperty(messages.count - 1, "text", output)
        onFailed: message => {
            if (messages.count && messages.get(messages.count - 1).role === "assistant") {
                messages.setProperty(messages.count - 1, "text", message);
                messages.setProperty(messages.count - 1, "error", true);
            } else {
                root.note(message);
            }
        }
    }

    ListModel {
        id: messages
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        // Empty state
        Column {
            anchors.centerIn: parent
            width: parent.width - 40
            spacing: 10
            visible: messages.count === 0

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Theme.icon.ai
                font.family: Theme.iconFont
                font.pixelSize: 56
                color: Theme.subtext
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Large language models"
                font.family: Theme.font
                font.pixelSize: Theme.sidebarFontSize + 5
                color: Theme.text
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                lineHeight: 1.3
                text: "Enter to send · Shift+Enter for a new line\n/model to switch models · /clear to start over\nCtrl+Tab to switch tabs · Esc to close"
                font.family: Theme.font
                font.pixelSize: Theme.sidebarFontSize - 1
                color: Theme.subtext
            }
        }

        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: 10
            model: messages
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            onCountChanged: Qt.callLater(positionViewAtEnd)
            onContentHeightChanged: if (llm.busy)
                positionViewAtEnd()

            delegate: Item {
                id: msg
                required property int index
                required property string role
                required property string text
                required property bool error
                readonly property bool isUser: role === "user"
                readonly property bool pending: role === "assistant" && text === "" && llm.busy && index === messages.count - 1

                width: ListView.view.width
                implicitHeight: bubble.implicitHeight

                Rectangle {
                    id: bubble
                    anchors.right: msg.isUser ? parent.right : undefined
                    width: msg.isUser ? Math.min(parent.width * 0.85, body.implicitWidth + 24) : parent.width
                    implicitHeight: content.implicitHeight + 20
                    radius: Theme.smallRadius
                    color: msg.isUser ? Theme.alpha(Theme.accent, 0.18) : msg.role === "note" ? "transparent" : Theme.surface0
                    border.width: msg.error ? 1 : 0
                    border.color: Theme.red

                    ColumnLayout {
                        id: content
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 4

                        TextEdit {
                            id: body
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            textFormat: msg.role === "assistant" && !msg.error ? TextEdit.MarkdownText : TextEdit.PlainText
                            text: msg.pending ? (llm.status || "Thinking…") : msg.text
                            font.family: Theme.font
                            font.pixelSize: msg.role === "note" ? Theme.sidebarFontSize - 1 : Theme.sidebarFontSize
                            font.italic: msg.pending || msg.role === "note"
                            color: msg.error ? Theme.red : msg.pending || msg.role === "note" ? Theme.subtext : Theme.text
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.base
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }

                        IconButton {
                            Layout.alignment: Qt.AlignRight
                            visible: msg.role === "assistant" && !msg.pending && !msg.error && msg.text !== ""
                            icon: Theme.icon.copy
                            size: 24
                            onClicked: Quickshell.clipboardText = msg.text
                        }
                    }
                }
            }
        }
    }

    // Model chips while typing "/model …", like the picker above.
    Flow {
        Layout.fillWidth: true
        visible: input.text.startsWith("/model") && bar.models.length > 0
        spacing: 6

        Repeater {
            model: bar.models

            Chip {
                required property string modelData
                text: modelData
                active: modelData === bar.model
                onClicked: {
                    bar.setModel(modelData);
                    input.text = "";
                    input.focusInput();
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        TextBox {
            id: input
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(Math.max(44, area.implicitHeight + 8), 160)
            placeholder: bar.backend ? `Message ${bar.backend === "claude" ? "Claude" : "Ollama"} (${bar.model})` : "No AI backend available"
            onSubmitted: root.submit()
        }

        IconButton {
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: 6
            filled: true
            icon: llm.busy ? Theme.icon.stop : Theme.icon.send
            onClicked: llm.busy ? root.stop() : root.submit()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: bar.backend === "claude" ? "Claude Code login · web search enabled" : bar.backend === "ollama" ? "Local · Ollama" : ""
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 2
            color: Theme.subtext
        }
        Chip {
            text: "/model"
            onClicked: bar.modelsOpen = !bar.modelsOpen
        }
        Chip {
            text: "/clear"
            onClicked: root.clear()
        }
    }
}
