pragma Singleton
// Persisted sidebar state (~/.local/state/quickshell/.../sidebar.json).
// Each tab remembers its own backend and model, keyed by prefix:
// ai = chat, tr = translate, sp = spell check.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    readonly property alias s: adapter

    FileView {
        path: Quickshell.statePath("sidebar.json")
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter

            property int tab: 0

            // "" = auto (Claude if available, else Ollama).
            property string aiBackend: ""
            property string aiClaudeModel: "sonnet"
            property string aiOllamaModel: ""

            // "trans" = translate-shell (Google); otherwise "claude" / "ollama".
            property string trBackend: "trans"
            property string trClaudeModel: "haiku"
            property string trOllamaModel: ""
            property string trFrom: "auto"
            property string trTo: "en"

            property string spBackend: ""
            property string spClaudeModel: "sonnet"
            property string spOllamaModel: ""
            property string spLang: "auto"
        }
    }
}
