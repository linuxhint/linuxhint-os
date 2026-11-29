/*
 *  Stand-in for the Utils singleton of Plasma's Welcome app, for tests
 *  only. Same functions as src/public/utils.h in plasma-welcome 6.8.3.
 *
 *  runCommand() does not run anything. It records the command in "calls"
 *  and answers from "answers": the first entry whose "match" text is found
 *  in the command wins. No match means exit code 0 and no output.
 */

pragma Singleton

import QtQuick

QtObject {
    id: utils

    property var answers: []
    property var calls: []
    property var launched: []
    property string shortcutText: "Ctrl+Shift+Esc"

    function runCommand(command: string, callback: var) {
        utils.calls = utils.calls.concat([command]);
        let code = 0;
        let output = "";
        for (const answer of utils.answers) {
            if (command.indexOf(answer.match) >= 0) {
                code = answer.code ?? 0;
                output = answer.output ?? "";
                break;
            }
        }
        if (typeof callback === "function") {
            Qt.callLater(callback, code, output);
        }
    }

    function launchApp(program: string) {
        utils.launched = utils.launched.concat([program]);
    }

    function copyToClipboard(content: string) {
    }

    function isMac(): bool {
        return false;
    }

    function globalShortcutText(componentName: string, actionId: string): string {
        return utils.shortcutText;
    }
}
