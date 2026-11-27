// Backend + model picker. Choices are saved per tab under `prefix`
// (Settings.s.<prefix>Backend / <prefix>ClaudeModel / <prefix>OllamaModel).
import QtQuick
import QtQuick.Layouts
import qs

ColumnLayout {
    id: root

    property string prefix
    // Translate tab: offer translate-shell ("Google") alongside the LLMs.
    property bool allowTrans: false
    property bool modelsOpen: false

    readonly property string saved: Settings.s[prefix + "Backend"]
    readonly property string backend: allowTrans && saved === "trans" ? "trans" : Backends.resolve(saved)
    readonly property var models: backend === "claude" ? Backends.claudeModels : backend === "ollama" ? Backends.ollamaModels : []
    readonly property string model: {
        if (backend === "claude")
            return Settings.s[prefix + "ClaudeModel"];
        if (backend === "ollama") {
            const m = Settings.s[prefix + "OllamaModel"];
            return models.includes(m) ? m : (models[0] ?? "");
        }
        return "";
    }

    function setBackend(key) {
        Settings.s[prefix + "Backend"] = key;
    }

    function setModel(name) {
        if (backend === "claude")
            Settings.s[prefix + "ClaudeModel"] = name;
        else if (backend === "ollama")
            Settings.s[prefix + "OllamaModel"] = name;
    }

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Segmented {
            options: (root.allowTrans ? [
                    {
                        key: "trans",
                        label: "Google"
                    }
                ] : []).concat([
                {
                    key: "claude",
                    label: "Claude",
                    enabled: Backends.claudeAvailable
                },
                {
                    key: "ollama",
                    label: "Ollama",
                    enabled: Backends.ollamaAvailable
                }
            ])
            current: root.backend
            onPicked: key => root.setBackend(key)
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            visible: root.models.length > 0
            text: root.model
            icon: Theme.icon.chevron
            active: root.modelsOpen
            onClicked: root.modelsOpen = !root.modelsOpen
        }
    }

    Flow {
        Layout.fillWidth: true
        visible: root.modelsOpen && root.models.length > 0
        spacing: 6

        Repeater {
            model: root.models

            Chip {
                required property string modelData
                text: modelData
                active: modelData === root.model
                onClicked: {
                    root.setModel(modelData);
                    root.modelsOpen = false;
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: root.backend === ""
        wrapMode: Text.Wrap
        text: "No AI backend found. Log in with `claude`, or start Ollama and pull a model (`ollama pull gemma3`)."
        font.family: Theme.font
        font.pixelSize: Theme.sidebarFontSize - 2
        color: Theme.red
    }
}
