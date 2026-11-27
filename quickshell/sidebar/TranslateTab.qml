// Translator: translate-shell (Google, auto-translates as you type) or an LLM
// (Enter to translate; better at Korean tone and politeness levels).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs

ColumnLayout {
    id: root

    readonly property var names: ({
            auto: "Detect",
            en: "English",
            de: "German",
            ko: "Korean"
        })
    readonly property string from: Settings.s.trFrom
    readonly property string to: Settings.s.trTo
    readonly property bool busy: trans.running || llm.busy
    property string result: ""
    property string error: ""

    function focusInput() {
        input.focusInput();
    }

    function swap() {
        const oldFrom = from;
        Settings.s.trFrom = to;
        Settings.s.trTo = oldFrom === "auto" ? (to === "en" ? "de" : "en") : oldFrom;
        if (result)
            input.text = result;
    }

    function translate() {
        const text = input.text.trim();
        debounce.stop();
        error = "";
        if (!text) {
            result = "";
            llm.cancel();
            trans.pending = null;
            return;
        }
        if (bar.backend === "trans") {
            llm.cancel();
            // One request at a time; a newer one waits and replaces the stale result.
            trans.pending = [text, `${from === "auto" ? "" : from}:${to}`];
            if (!trans.running)
                trans.next();
        } else {
            trans.pending = null;
            llm.send(text);
        }
    }

    spacing: 10

    BackendBar {
        id: bar
        prefix: "tr"
        allowTrans: true
        Layout.fillWidth: true
        onBackendChanged: if (input.text.trim())
            root.translate()
        onModelChanged: if (backend !== "trans" && input.text.trim())
            root.translate()
    }

    // --- languages ---
    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 8
        rowSpacing: 6

        Text {
            text: "From"
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 1
            color: Theme.subtext
        }
        Segmented {
            options: ["auto", "en", "de", "ko"].map(k => ({
                        key: k,
                        label: root.names[k]
                    }))
            current: root.from
            onPicked: key => {
                Settings.s.trFrom = key;
                root.translate();
            }
        }
        IconButton {
            Layout.rowSpan: 2
            icon: Theme.icon.swap
            onClicked: root.swap()
        }

        Text {
            text: "To"
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 1
            color: Theme.subtext
        }
        Segmented {
            options: ["en", "de", "ko"].map(k => ({
                        key: k,
                        label: root.names[k]
                    }))
            current: root.to
            onPicked: key => {
                Settings.s.trTo = key;
                root.translate();
            }
        }
    }

    TextBox {
        id: input
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 1
        placeholder: bar.backend === "trans" ? "Type to translate…" : "Type, then press Enter to translate…"
        onSubmitted: root.translate()
        onTextChanged: if (bar.backend === "trans")
            debounce.restart()
    }

    Timer {
        id: debounce
        interval: 600
        onTriggered: root.translate()
    }

    // --- output ---
    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 1
        radius: Theme.smallRadius
        color: Theme.mantle
        border.width: 1
        border.color: Theme.surface0

        Flickable {
            anchors.fill: parent
            anchors.margins: 12
            anchors.bottomMargin: 44
            clip: true
            contentHeight: output.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: output
                width: parent.width
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                text: root.error || (llm.busy ? llm.output : root.result) || (root.busy ? "Translating…" : "")
                font.family: Theme.font
                font.pixelSize: Theme.sidebarFontSize + 1
                color: root.error ? Theme.red : Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.base
            }
        }

        Text {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 12
            text: `${root.names[root.from]} → ${root.names[root.to]} · ${bar.backend === "trans" ? "Google" : bar.model}`
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 2
            color: Theme.subtext
        }

        IconButton {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6
            visible: root.result !== "" && !root.busy
            icon: Theme.icon.copy
            onClicked: Quickshell.clipboardText = root.result
        }
    }

    Process {
        id: trans
        property var pending: null // [text, "from:to"]

        function next() {
            // Text goes through stdin so input starting with "-" isn't read as an option.
            command = ["sh", "-c", 'printf %s "$1" | trans -4 -b -no-ansi -no-autocorrect "$2"', "sh", pending[0], pending[1]];
            pending = null;
            running = true;
        }

        stdout: StdioCollector {
            onStreamFinished: if (!trans.pending && text.trim())
                root.result = text.trim()
        }
        stderr: StdioCollector {
            id: transErr
        }
        onExited: code => {
            if (pending)
                return next();
            if (code !== 0)
                root.error = transErr.text.trim() || `trans failed (exit ${code}). Are you online?`;
        }
    }

    LlmStream {
        id: llm
        backend: bar.backend === "trans" ? "" : bar.backend
        model: bar.model
        systemPrompt: `You are a translation engine. Translate the text the user sends ${root.from === "auto" ? "(detect its language)" : "from " + root.names[root.from]} into ${root.names[root.to]}. ` + "Preserve meaning, tone, formatting and line breaks. For Korean, use natural phrasing and keep the politeness level of the source; if unclear, use polite 해요체. " + "Reply with the translation only — no quotes, notes or explanations."
        onFinished: text => root.result = text.trim()
        onFailed: message => root.error = message
    }
}
