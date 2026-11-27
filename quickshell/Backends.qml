pragma Singleton
// Detects which AI backends are usable. Refreshed whenever the sidebar opens,
// so starting ollama or pulling a model shows up without a reload.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Absolute path: Hyprland's exec environment may not have ~/.local/bin on PATH.
    property string claudePath: ""
    property bool ollamaInstalled: false
    property bool ollamaRunning: false
    property var ollamaModels: []

    readonly property bool claudeAvailable: claudePath !== ""
    readonly property bool ollamaAvailable: ollamaRunning && ollamaModels.length > 0
    readonly property var claudeModels: ["haiku", "sonnet", "opus"]

    // Saved choice if it still works, otherwise Claude, then Ollama.
    function resolve(saved) {
        if (saved === "claude" && claudeAvailable)
            return "claude";
        if (saved === "ollama" && ollamaAvailable)
            return "ollama";
        if (claudeAvailable)
            return "claude";
        if (ollamaAvailable)
            return "ollama";
        return "";
    }

    function refresh() {
        which.running = true;
        tags.running = true;
    }

    Process {
        id: which
        running: true
        command: ["sh", "-c", "command -v claude || { [ -x \"$HOME/.local/bin/claude\" ] && echo \"$HOME/.local/bin/claude\"; }; command -v ollama >/dev/null && echo OLLAMA; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.ollamaInstalled = lines.includes("OLLAMA");
                root.claudePath = lines.find(l => l.startsWith("/")) ?? "";
            }
        }
    }

    Process {
        id: tags
        running: true
        command: ["curl", "-sf", "--max-time", "2", "http://localhost:11434/api/tags"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.ollamaModels = JSON.parse(text).models.map(m => m.name);
                    root.ollamaRunning = true;
                } catch (e) {
                    root.ollamaModels = [];
                    root.ollamaRunning = false;
                }
            }
        }
    }
}
