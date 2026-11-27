// Spelling & writing:
//  - hunspell (en_US / de_DE) flags misspelled words live
//  - LanguageTool checks grammar (local server, started on first use)
//  - "Improve" rewrites the text with Claude / Ollama; the only option for Korean
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs

ColumnLayout {
    id: root

    readonly property var names: ({
            auto: "Auto",
            en: "English",
            de: "German",
            ko: "Korean"
        })
    readonly property bool hasHangul: /[ᄀ-ᇿ㄰-㆏가-힯]/.test(input.text)
    // Effective language: Auto picks Korean when the text contains Hangul.
    readonly property string lang: Settings.s.spLang === "auto" && hasHangul ? "ko" : Settings.s.spLang
    readonly property bool korean: lang === "ko"

    property var misspelled: [] // [{ word, suggestions }]
    property string expandedWord: ""
    property var ignored: []
    property var grammar: [] // LanguageTool matches
    property bool grammarChecked: false
    property string grammarStatus: ""
    property string improved: ""
    property string improveError: ""
    property bool applying: false

    function focusInput() {
        input.focusInput();
    }

    function isWordChar(c) {
        return c !== undefined && (c.toLowerCase() !== c.toUpperCase() || /[0-9_'’-]/.test(c));
    }

    // Replace whole-word occurrences only ("Haus" must not touch "Hausaufgabe").
    function replaceWord(text, word, replacement) {
        let out = "", i = 0;
        for (;;) {
            const j = text.indexOf(word, i);
            if (j < 0)
                break;
            const whole = !isWordChar(text[j - 1]) && !isWordChar(text[j + word.length]);
            out += text.slice(i, j) + (whole ? replacement : word);
            i = j + word.length;
        }
        return out + text.slice(i);
    }

    function setText(text) {
        applying = true;
        input.text = text;
        applying = false;
    }

    function fixWord(word, replacement) {
        expandedWord = "";
        setText(replaceWord(input.text, word, replacement));
    }

    function applyGrammar(match, replacement) {
        const delta = replacement.length - match.length;
        setText(input.text.slice(0, match.offset) + replacement + input.text.slice(match.offset + match.length));
        grammar = grammar.filter(m => m !== match).map(m => m.offset > match.offset ? Object.assign({}, m, {
                offset: m.offset + delta
            }) : m);
    }

    // --- hunspell ---------------------------------------------------------

    function runSpell() {
        const text = input.text;
        if (hunspell.running) {
            hunspell.again = true;
            return;
        }
        if (korean || !text.trim()) {
            misspelled = [];
            return;
        }
        const dicts = {
            auto: "en_US,de_DE",
            en: "en_US",
            de: "de_DE"
        }[lang];
        // "^" prefixes stop hunspell from reading lines as pipe commands.
        hunspell.command = ["sh", "-c", 'printf "%s\\n" "$1" | sed "s/^/^/" | hunspell -a -d "$2"', "sh", text, dicts];
        hunspell.running = true;
    }

    function parseSpell(out) {
        const seen = {};
        const words = [];
        for (const line of out.split("\n")) {
            const m = line.match(/^& (\S+) \d+ \d+: (.*)$/) || line.match(/^# (\S+) \d+$/);
            if (!m || seen[m[1]] || ignored.includes(m[1]) || /[㄰-㆏가-힯]/.test(m[1]))
                continue;
            seen[m[1]] = true;
            words.push({
                word: m[1],
                suggestions: m[2] ? m[2].split(", ").slice(0, 6) : []
            });
        }
        misspelled = words;
    }

    Timer {
        id: spellDebounce
        interval: 350
        onTriggered: root.runSpell()
    }

    Process {
        id: hunspell
        // Text changed mid-check: rerun instead of showing stale results.
        property bool again: false
        stdout: StdioCollector {
            onStreamFinished: if (!hunspell.again)
                root.parseSpell(text)
        }
        onExited: if (again) {
            again = false;
            root.runSpell();
        }
    }

    // --- LanguageTool -----------------------------------------------------

    function checkGrammar() {
        if (!input.text.trim() || korean)
            return;
        grammarStatus = "Checking grammar…";
        ltCheck.command = ["curl", "-s", "--max-time", "60", "http://localhost:8081/v2/check", "--data-urlencode", "language=" + {
                auto: "auto",
                en: "en-US",
                de: "de-DE"
            }[lang], "--data-urlencode", "text=" + input.text];
        ltCheck.running = true;
    }

    Process {
        id: ltCheck
        stdout: StdioCollector {
            id: ltOut
        }
        onExited: code => {
            if (code === 7) {
                // Connection refused: start the server and retry once it answers.
                root.grammarStatus = "Starting LanguageTool…";
                ltServer.running = true;
                ltWait.tries = 0;
                ltWait.start();
                return;
            }
            try {
                // hunspell already covers plain misspellings.
                root.grammar = JSON.parse(ltOut.text).matches.filter(m => !/SPELLER|MORFOLOGIK|HUNSPELL/.test(m.rule.id));
                root.grammarChecked = true;
                root.grammarStatus = "";
            } catch (e) {
                root.grammarStatus = `LanguageTool check failed (curl exit ${code}).`;
            }
        }
    }

    // Lives as long as quickshell; ~1 GB RAM, only started on first check.
    Process {
        id: ltServer
        command: ["languagetool", "--http", "--port", "8081"]
    }

    Timer {
        id: ltWait
        property int tries: 0
        interval: 1000
        repeat: true
        onTriggered: {
            if (++tries > 45) {
                stop();
                root.grammarStatus = "LanguageTool did not start. Try `languagetool --http` in a terminal.";
            } else if (!ltPing.running) {
                ltPing.running = true;
            }
        }
    }

    Process {
        id: ltPing
        command: ["curl", "-sf", "--max-time", "1", "http://localhost:8081/v2/languages", "-o", "/dev/null"]
        onExited: code => {
            if (code === 0 && ltWait.running) {
                ltWait.stop();
                root.checkGrammar();
            }
        }
    }

    // --- Improve (LLM) ----------------------------------------------------

    function improve() {
        if (!input.text.trim())
            return;
        improved = "";
        improveError = "";
        llm.send(input.text);
    }

    LlmStream {
        id: llm
        backend: bar.backend
        model: bar.model
        systemPrompt: "You are a writing assistant. Correct spelling, grammar and punctuation in the user's text" + (root.korean ? ", including Korean spacing (띄어쓰기) and particles" : "") + ", and lightly improve clarity and style. " + "Keep the original language, meaning, tone, formatting and politeness level. Never translate. " + "Reply with the improved text only — no explanations, no quotes."
        onFinished: text => root.improved = text.trim()
        onFailed: message => root.improveError = message
    }

    // --- UI ---------------------------------------------------------------

    spacing: 10

    BackendBar {
        id: bar
        prefix: "sp"
        Layout.fillWidth: true
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Segmented {
            options: ["auto", "en", "de", "ko"].map(k => ({
                        key: k,
                        label: root.names[k]
                    }))
            current: Settings.s.spLang
            onPicked: key => Settings.s.spLang = key
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            visible: Settings.s.spLang === "auto" && input.text.trim() !== ""
            text: root.korean ? "Korean detected" : "EN + DE"
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 2
            color: Theme.subtext
        }
    }

    onLangChanged: {
        grammar = [];
        grammarChecked = false;
        spellDebounce.restart();
    }

    TextBox {
        id: input
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 1
        submitOnEnter: false
        placeholder: "Write or paste text to check…"
        onTextChanged: {
            spellDebounce.restart();
            if (!root.applying) {
                root.grammar = [];
                root.grammarChecked = false;
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Chip {
            visible: !root.korean
            icon: Theme.icon.check
            text: ltCheck.running || ltWait.running ? "Checking…" : "Check grammar"
            enabled: input.text.trim() !== "" && !ltCheck.running && !ltWait.running
            onClicked: root.checkGrammar()
        }
        Item {
            Layout.fillWidth: true
        }
        Chip {
            icon: Theme.icon.magic
            text: llm.busy ? "Improving…" : "Improve"
            active: true
            tint: Theme.accent2
            enabled: input.text.trim() !== "" && bar.backend !== ""
            onClicked: llm.busy ? llm.cancel() : root.improve()
        }
    }

    // --- results ---
    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 1
        clip: true
        contentHeight: results.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        ColumnLayout {
            id: results
            width: parent.width
            spacing: 12

            Text {
                Layout.fillWidth: true
                visible: root.korean
                wrapMode: Text.Wrap
                text: "Korean: hunspell and LanguageTool don't handle Korean well — use Improve for spelling, spacing and grammar."
                font.family: Theme.font
                font.pixelSize: Theme.sidebarFontSize - 1
                color: Theme.subtext
            }

            // Spelling (hunspell)
            ColumnLayout {
                Layout.fillWidth: true
                visible: !root.korean && root.misspelled.length > 0
                spacing: 6

                SectionLabel {
                    text: `Spelling · ${root.misspelled.length}`
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.misspelled

                        Chip {
                            required property var modelData
                            text: modelData.word
                            active: root.expandedWord === modelData.word
                            tint: Theme.red
                            onClicked: root.expandedWord = active ? "" : modelData.word
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    visible: root.expandedWord !== ""
                    spacing: 6

                    Repeater {
                        model: root.misspelled.find(w => w.word === root.expandedWord)?.suggestions ?? []

                        Chip {
                            required property string modelData
                            text: modelData
                            tint: Theme.green
                            onClicked: root.fixWord(root.expandedWord, modelData)
                        }
                    }
                    Chip {
                        text: "Ignore"
                        onClicked: {
                            root.ignored = root.ignored.concat([root.expandedWord]);
                            root.misspelled = root.misspelled.filter(w => w.word !== root.expandedWord);
                            root.expandedWord = "";
                        }
                    }
                }
            }

            // Grammar (LanguageTool)
            ColumnLayout {
                Layout.fillWidth: true
                visible: !root.korean && (root.grammarStatus !== "" || root.grammarChecked)
                spacing: 6

                SectionLabel {
                    text: root.grammarStatus || (root.grammar.length ? `Grammar · ${root.grammar.length}` : "Grammar · no issues found")
                }

                Repeater {
                    model: root.grammar

                    Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: cardCol.implicitHeight + 16
                        radius: Theme.smallRadius
                        color: Theme.surface0

                        ColumnLayout {
                            id: cardCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                textFormat: Text.StyledText
                                text: `<s>${input.text.substr(card.modelData.offset, card.modelData.length).replace(/&/g, "&amp;").replace(/</g, "&lt;")}</s>  —  ${card.modelData.message.replace(/&/g, "&amp;").replace(/</g, "&lt;")}`
                                font.family: Theme.font
                                font.pixelSize: Theme.sidebarFontSize - 1
                                color: Theme.text
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                visible: card.modelData.replacements.length > 0

                                Repeater {
                                    model: card.modelData.replacements.slice(0, 5)

                                    Chip {
                                        required property var modelData
                                        text: modelData.value || "(remove)"
                                        tint: Theme.green
                                        onClicked: root.applyGrammar(card.modelData, modelData.value)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Improved text (LLM)
            ColumnLayout {
                Layout.fillWidth: true
                visible: llm.busy || root.improved !== "" || root.improveError !== ""
                spacing: 6

                SectionLabel {
                    text: llm.busy ? `Improving with ${bar.model}…` : "Improved"
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: improvedCol.implicitHeight + 20
                    radius: Theme.smallRadius
                    color: Theme.mantle
                    border.width: 1
                    border.color: root.improveError ? Theme.red : Theme.alpha(Theme.accent2, 0.5)

                    ColumnLayout {
                        id: improvedCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 6

                        TextEdit {
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            text: root.improveError || (llm.busy ? llm.output : root.improved)
                            font.family: Theme.font
                            font.pixelSize: Theme.sidebarFontSize
                            color: root.improveError ? Theme.red : Theme.text
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.base
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            visible: root.improved !== "" && !llm.busy
                            spacing: 6

                            Chip {
                                icon: Theme.icon.copy
                                text: "Copy"
                                onClicked: Quickshell.clipboardText = root.improved
                            }
                            Chip {
                                icon: Theme.icon.replace
                                text: "Replace"
                                active: true
                                onClicked: {
                                    input.text = root.improved;
                                    root.improved = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component SectionLabel: Text {
        Layout.fillWidth: true
        font.family: Theme.font
        font.pixelSize: Theme.sidebarFontSize - 1
        font.weight: Font.DemiBold
        color: Theme.subtext
    }
}
