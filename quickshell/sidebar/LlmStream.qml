// Streams one LLM reply from either the Claude Code CLI or Ollama.
//
// Claude runs as `claude -p` with stream-json on stdin/stdout, so it uses the
// Claude Code login (no API key). In `conversation` mode the process stays alive
// between turns and the session is resumed (`--resume`) if it has to be
// restarted, e.g. for a model switch. Otherwise each send() is a fresh,
// unpersisted one-shot.
//
// Ollama goes through its HTTP API; history is kept client-side.
import QtQuick
import Quickshell
import Quickshell.Io
import qs

Scope {
    id: root

    property string backend: "" // "claude" | "ollama"
    property string model: ""
    property string systemPrompt: ""
    property bool conversation: false
    // Claude Code tools to allow (e.g. WebSearch); empty = plain chat.
    property var claudeTools: []
    // Extra top-level fields for Ollama's /api/chat, e.g. ({ think: false }).
    property var ollamaExtra: ({})

    property bool busy: false
    property string status: ""
    property string output: ""

    signal finished(string text)
    signal failed(string message)

    property var _ollamaHistory: []
    property var _ollamaTurn: []
    property string _claudeSession: ""
    property string _claudeKey: ""
    property string _pending: ""

    function send(text) {
        if (!backend) {
            failed("No AI backend available. Log in to Claude Code (`claude`) or pull an Ollama model (`ollama pull gemma3`).");
            return;
        }
        cancel();
        output = "";
        status = "";
        busy = true;
        if (backend === "claude")
            _sendClaude(text);
        else
            _sendOllama(text);
    }

    function cancel() {
        if (!busy)
            return;
        busy = false;
        status = "";
        _pending = "";
        _stop(ollamaProc);
        _stop(claudeProc);
    }

    function reset() {
        cancel();
        _stop(claudeProc);
        _ollamaHistory = [];
        _claudeSession = "";
        output = "";
    }

    // --- process plumbing -------------------------------------------------

    // Killed processes still report exit; `expected` keeps that from being
    // treated as a failure of the next request.
    function _stop(proc) {
        if (proc.running) {
            proc.expected = true;
            proc.running = false;
        }
    }

    function _launch(proc) {
        if (proc.running) {
            _stop(proc);
            relaunch.proc = proc;
            relaunch.restart();
        } else {
            proc.running = true;
        }
    }

    Timer {
        id: relaunch
        property var proc
        interval: 30
        onTriggered: proc.running ? restart() : proc.running = true
    }

    // --- Claude -----------------------------------------------------------

    function _claudeCommand() {
        const tools = claudeTools.join(",");
        const args = [Backends.claudePath, "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--verbose", "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands", "--model", model, "--system-prompt", systemPrompt, "--tools", tools];
        if (tools)
            args.push("--allowedTools", tools);
        if (!conversation)
            args.push("--no-session-persistence");
        else if (_claudeSession)
            args.push("--resume", _claudeSession);
        return args;
    }

    function _sendClaude(text) {
        const msg = JSON.stringify({
            type: "user",
            message: {
                role: "user",
                content: text
            }
        }) + "\n";
        const key = model + "\n" + systemPrompt;
        if (conversation && claudeProc.running && key === _claudeKey) {
            claudeProc.write(msg);
            return;
        }
        _pending = msg;
        _claudeKey = key;
        claudeProc.command = _claudeCommand();
        _launch(claudeProc);
    }

    function _claudeLine(line) {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (conversation && ev.session_id)
            _claudeSession = ev.session_id;
        if (!busy)
            return;

        if (ev.type === "stream_event") {
            const e = ev.event;
            if (e.type === "content_block_start") {
                if (e.content_block.type.endsWith("tool_use"))
                    status = "Searching the web…";
                else if (e.content_block.type === "text" && output)
                    output += "\n\n";
            } else if (e.type === "content_block_delta" && e.delta.type === "text_delta") {
                status = "";
                output += e.delta.text;
            }
        } else if (ev.type === "result") {
            busy = false;
            status = "";
            if (ev.is_error)
                failed(ev.result || "Claude returned an error.");
            else
                finished(output);
            if (!conversation)
                _stop(claudeProc);
        }
    }

    Process {
        id: claudeProc
        property bool expected: false
        stdinEnabled: true
        workingDirectory: Quickshell.cacheDir
        onStarted: {
            expected = false;
            if (root._pending) {
                write(root._pending);
                root._pending = "";
            }
        }
        stdout: SplitParser {
            onRead: line => root._claudeLine(line)
        }
        stderr: StdioCollector {
            id: claudeErr
        }
        onExited: code => {
            if (expected) {
                expected = false;
                return;
            }
            if (root.busy) {
                root.busy = false;
                root.failed(claudeErr.text.trim() || `claude exited with code ${code}.`);
            }
        }
    }

    // --- Ollama -----------------------------------------------------------

    function _sendOllama(text) {
        const user = {
            role: "user",
            content: text
        };
        _ollamaTurn = conversation ? _ollamaHistory.concat([user]) : [user];
        const messages = (systemPrompt ? [
                {
                    role: "system",
                    content: systemPrompt
                }
            ] : []).concat(_ollamaTurn);
        ollamaProc.command = ["curl", "-sN", "http://localhost:11434/api/chat", "-d", JSON.stringify(Object.assign({}, ollamaExtra, {
                model: model,
                messages: messages,
                stream: true
            }))];
        _launch(ollamaProc);
    }

    function _ollamaLine(line) {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (!busy)
            return;
        if (ev.error) {
            busy = false;
            failed(`Ollama: ${ev.error}`);
            return;
        }
        if (ev.message?.content)
            output += ev.message.content;
        if (ev.done) {
            busy = false;
            if (conversation)
                _ollamaHistory = _ollamaTurn.concat([
                    {
                        role: "assistant",
                        content: output
                    }
                ]);
            finished(output);
        }
    }

    Process {
        id: ollamaProc
        property bool expected: false
        onStarted: expected = false
        stdout: SplitParser {
            onRead: line => root._ollamaLine(line)
        }
        onExited: code => {
            if (expected) {
                expected = false;
                return;
            }
            if (root.busy) {
                root.busy = false;
                root.failed(code === 7 ? "Could not reach Ollama at localhost:11434 — is `ollama serve` running?" : `Ollama request failed (curl exit ${code}).`);
            }
        }
    }
}
