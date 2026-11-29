/*
 *  Loads the Welcome pages one after another in a window of the size
 *  Plasma's Welcome app uses, with the stand-in Utils from qml-stubs, and
 *  checks that each one loads without errors, fits without scrolling and
 *  behaves as expected when its buttons are pressed.
 *
 *  Run by tests/desktop/run.sh:
 *    qml-qt6 --apptype widget -I qml-stubs PageHarness.qml -- <pages dir> [<screenshot dir>]
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Kirigami.ApplicationWindow {
    id: app

    // Same size as plasma-welcome's Main.qml.
    width: Kirigami.Units.gridUnit * 36
    height: Kirigami.Units.gridUnit * 32
    visible: true

    pageStack.globalToolBar.showNavigationButtons: Kirigami.ApplicationHeaderStyle.NoNavigationButtons
    pageStack.defaultColumnWidth: width

    // Stands in for the Back / Next bar of the real app.
    footer: QQC2.ToolBar {
        position: QQC2.ToolBar.Footer
        contentItem: RowLayout {
            QQC2.Button {
                text: "Back"
                icon.name: "go-previous-symbolic"
            }
            Item {
                Layout.fillWidth: true
            }
            QQC2.Button {
                text: "Next"
                icon.name: "go-next-symbolic"
            }
        }
    }

    readonly property var args: {
        const all = Qt.application.arguments;
        const cut = all.indexOf("--");
        return cut >= 0 ? all.slice(cut + 1) : [];
    }
    readonly property string pagesDir: args[0] ?? ""
    readonly property string shotsDir: args[1] ?? ""

    property int failures: 0
    property var steps: []
    property int stepIndex: -1
    property Item page: null

    function info(arch: string, extra: var): string {
        return JSON.stringify(Object.assign({
            arch: arch,
            admin: true,
            layout: "windows",
            colours: "light",
            monitor: "System Monitor",
            monitor_shortcut: "",
            office_installed: true,
            bottles_installed: false,
            profiles: {
                everyday: ["VLC media player", "KolourPaint"],
                office: arch === "x86_64" ? ["Thunderbird", "Zoom"] : ["Evolution", "Jitsi Meet"],
                developer: [],
                gaming: arch === "x86_64" ? ["Steam", "Lutris", "Heroic Games Launcher"] : [],
                "windows-apps": arch === "x86_64" ? ["Bottles"] : []
            }
        }, extra ?? {}));
    }

    function check(condition: bool, what: string) {
        if (condition) {
            console.log("  ok    " + what);
        } else {
            app.failures += 1;
            console.log("  FAIL  " + what);
        }
    }

    // Every item below "item" that has this property set to this value.
    function findAll(item: Item, property: string, value: var): list<Item> {
        let found = [];
        if (!item) {
            return found;
        }
        if (item[property] === value) {
            found.push(item);
        }
        const children = item.children ?? [];
        for (let i = 0; i < children.length; i++) {
            found = found.concat(app.findAll(children[i], property, value));
        }
        if (item.contentItem && children.indexOf(item.contentItem) < 0) {
            found = found.concat(app.findAll(item.contentItem, property, value));
        }
        return found;
    }

    function button(text: string): Item {
        const found = app.findAll(app.page, "text", text).filter(item => item.clicked !== undefined && item.visible);
        return found.length > 0 ? found[0] : null;
    }

    function hasText(text: string): bool {
        return app.allTexts().some(candidate => candidate.indexOf(text) >= 0);
    }

    function allTexts(): list<string> {
        let texts = [];
        const walk = item => {
            if (!item || item.visible === false) {
                return;
            }
            if (typeof item.text === "string" && item.text.length > 0) {
                texts.push(item.text);
            }
            const children = item.children ?? [];
            for (let i = 0; i < children.length; i++) {
                walk(children[i]);
            }
            if (item.contentItem && children.indexOf(item.contentItem) < 0) {
                walk(item.contentItem);
            }
        };
        walk(app.page);
        return texts;
    }

    function ranCommand(text: string): bool {
        return Welcome.Utils.calls.some(call => call.indexOf(text) >= 0);
    }

    function load(file: string, answers: var) {
        if (app.page) {
            app.pageStack.clear();
            app.page.destroy();
            app.page = null;
        }
        Welcome.Utils.calls = [];
        Welcome.Utils.launched = [];
        Welcome.Utils.answers = answers;
        const component = Qt.createComponent("file://" + app.pagesDir + "/" + file);
        if (component.status !== Component.Ready) {
            app.check(false, file + " loads: " + component.errorString());
            return;
        }
        app.page = component.createObject(null);
        app.check(app.page !== null, file + " loads");
        if (app.page) {
            app.pageStack.push(app.page);
        }
    }

    // The page content must fit: nothing may want more room than it has.
    function checkFits(name: string) {
        const content = app.page.contentItem.children[0];
        app.check(content.implicitHeight <= content.height + 1,
            name + " fits without scrolling (needs " + Math.round(content.implicitHeight) + " of " + Math.round(content.height) + " px high)");
        const wide = app.tooWide();
        app.check(wide.length === 0, name + " keeps all text inside the window" + (wide.length > 0 ? ": " + wide.join(" / ") : ""));
        const cut = app.findAll(app.page, "truncated", true).filter(item => item.visible);
        app.check(cut.length === 0, name + " has no text cut off" + (cut.length > 0 ? ": " + cut.map(item => item.text).join(" / ") : ""));
    }

    // Texts that stick out past the right edge of the page.
    function tooWide(): list<string> {
        let found = [];
        const walk = item => {
            if (!item || item.visible === false) {
                return;
            }
            if (typeof item.text === "string" && item.text.length > 0 && item.width > 0) {
                const right = item.mapToItem(app.page, item.width, 0).x;
                if (right > app.page.width + 1) {
                    found.push(item.text);
                }
            }
            const children = item.children ?? [];
            for (let i = 0; i < children.length; i++) {
                walk(children[i]);
            }
            if (item.contentItem && children.indexOf(item.contentItem) < 0) {
                walk(item.contentItem);
            }
        };
        walk(app.page);
        return found;
    }

    function shot(name: string) {
        if (app.shotsDir.length === 0) {
            return;
        }
        app.pageStack.grabToImage(result => {
            result.saveToFile(app.shotsDir + "/" + name + ".png");
        });
    }

    Component.onCompleted: {
        if (app.pagesDir.length === 0) {
            console.log("Usage: PageHarness.qml -- <pages dir> [<screenshot dir>]");
            Qt.exit(2);
            return;
        }
        app.steps = [
            // ---- Choose your layout ----
            () => app.load("01-ChooseLayout.qml", [{ match: "welcome-info", output: app.info("x86_64") }]),
            () => {
                console.log("Choose your layout");
                app.checkFits("layout page");
                app.check(app.ranCommand("welcome-info"), "asks which layout is in use");
                app.check(app.button("Windows-style") !== null && app.button("Mac-style") !== null, "offers both layouts");
                app.check(app.button("Windows-style").current === true, "Windows-style is marked as in use at first");
                app.shot("01-layout-windows");
            },
            () => app.button("Mac-style").clicked(),
            () => {
                app.check(app.ranCommand("welcome-layout layout mac"), "Mac-style runs: welcome-layout layout mac");
                app.check(app.button("Mac-style").current === true, "Mac-style is marked as in use afterwards");
                app.check(app.hasText("The Mac-style layout is now in use."), "says that the layout changed");
                app.shot("01-layout-mac");
            },
            () => app.button("Dark").clicked(),
            () => {
                app.check(app.ranCommand("welcome-layout colours dark"), "Dark runs: welcome-layout colours dark");
                app.check(app.hasText("Dark colours are now in use."), "says that the colours changed");
                app.shot("01-layout-mac-dark");
            },
            () => app.load("01-ChooseLayout.qml", [
                { match: "welcome-info", output: app.info("x86_64") },
                { match: "welcome-layout layout", code: 3, output: "The command failed" }
            ]),
            () => app.button("Mac-style").clicked(),
            () => {
                app.check(app.button("Windows-style").current === true, "a failed change leaves Windows-style marked");
                app.check(app.hasText("That could not be changed"), "a failed change is explained in plain words");
                app.check(!app.hasText("The command"), "the raw error text is not shown");
                app.shot("01-layout-failed");
            },

            () => app.load("01-ChooseLayout.qml", [{ match: "welcome-info", output: app.info("x86_64", { layout: "other", colours: "other" }) }]),
            () => {
                app.check(app.button("Windows-style").current === false && app.button("Mac-style").current === false, "nothing is marked when another theme is in use");
                app.check(!app.hasText("In use"), "and nothing claims to be in use");
            },

            // ---- What will you use this computer for? ----
            () => app.load("02-SetUpApps.qml", [{ match: "welcome-info", output: app.info("x86_64") }]),
            () => {
                console.log("What will you use this computer for? (x86_64)");
                app.checkFits("apps page");
                for (const name of ["Everyday", "Office", "Developer", "Gaming"]) {
                    app.check(app.button(name) !== null, "offers " + name);
                }
                app.check(app.hasText("Adds VLC media player and KolourPaint."), "lists the apps from the data files");
                app.check(app.hasText("LibreOffice is already installed."), "mentions LibreOffice when it is there");
                app.check(app.button("Set up").enabled === false, "Set up is off until something is ticked");
                app.button("Everyday").clicked();
                app.button("Gaming").clicked();
            },
            () => {
                app.check(app.button("Set up").enabled === true, "Set up is on once something is ticked");
                app.shot("02-apps-x86_64");
            },
            () => app.button("Set up").clicked(),
            () => {
                app.check(app.ranCommand("apps-install-profile --start everyday gaming"), "Set up runs: apps-install-profile --start everyday gaming");
                app.check(app.hasText("Your apps are on their way."), "says that the install has started");
                app.shot("02-apps-started");
            },
            () => app.load("02-SetUpApps.qml", [
                { match: "welcome-info", output: app.info("aarch64", { office_installed: false }) },
                { match: "--start", code: 3 }
            ]),
            () => {
                console.log("What will you use this computer for? (aarch64)");
                app.checkFits("apps page on aarch64");
                app.check(app.button("Gaming") === null, "Gaming is hidden on aarch64");
                app.check(app.hasText("Adds Evolution and Jitsi Meet."), "Office lists the apps for this kind of computer");
                app.check(!app.hasText("LibreOffice is already installed."), "does not claim LibreOffice when it is missing");
                app.button("Office").clicked();
            },
            () => app.button("Set up").clicked(),
            () => {
                app.check(app.hasText("Apps are already being installed."), "explains when an install is already running");
                app.shot("02-apps-aarch64");
            },
            () => app.load("02-SetUpApps.qml", [{ match: "welcome-info", code: 1, output: "broken" }]),
            () => {
                app.check(app.button("Everyday") !== null && app.button("Gaming") === null, "still usable when welcome-info fails (Gaming hidden)");
            },

            // ---- Coming from Windows? ----
            () => {
                Welcome.Utils.shortcutText = "Meta+Esc";
                app.load("03-ComingFromWindows.qml", [{ match: "welcome-info", output: app.info("x86_64", { monitor: "Task Manager", monitor_shortcut: "Ctrl+Shift+Esc" }) }]);
            },
            () => {
                console.log("Coming from Windows? (x86_64)");
                app.checkFits("windows page");
                app.check(app.hasText("Task Manager") && app.hasText("Press Ctrl+Shift+Esc to open it."), "uses the name and the shortcut from the app's own entry");
                app.check(app.button("Install Bottles") !== null, "offers Bottles on x86_64");
                app.check(app.hasText("but not all of them do"), "is honest that not every Windows program works");
                app.shot("03-windows-x86_64");
            },
            () => app.button("Install Bottles").clicked(),
            () => {
                app.check(app.ranCommand("apps-install-profile --start windows-apps"), "Install Bottles runs: apps-install-profile --start windows-apps");
                app.check(app.hasText("Bottles is on its way."), "says that the install has started");
            },
            () => {
                Welcome.Utils.shortcutText = "Unassigned";
                app.load("03-ComingFromWindows.qml", [{ match: "welcome-info", output: app.info("aarch64", { layout: "mac" }) }]);
            },
            () => {
                console.log("Coming from Windows? (aarch64)");
                app.checkFits("windows page on aarch64");
                app.check(app.button("Install Bottles") === null, "no Bottles button on aarch64");
                app.check(app.hasText("cannot run on this one"), "explains why on aarch64");
                app.check(app.hasText("Find it in the start menu."), "no shortcut is shown when none is set");
                app.check(app.hasText("Top left corner. Or press the Windows key."), "start menu hint follows the layout");
                app.shot("03-windows-aarch64");
                Welcome.Utils.shortcutText = "Ctrl+Shift+Esc";
            },

            // ---- Updates and safety ----
            () => app.load("04-UpdatesAndSafety.qml", []),
            () => {
                console.log("Updates and safety");
                app.checkFits("updates page");
                app.check(app.button("Open Updates") !== null, "has the Open Updates button");
                app.shot("04-updates");
            },
            () => app.button("Open Updates").clicked(),
            () => {
                app.check(Welcome.Utils.launched.indexOf("org.linuxhint.updates") >= 0, "Open Updates launches org.linuxhint.updates");
            }
        ];
        stepTimer.start();
    }

    // Give the page a moment between steps to lay itself out and to get
    // the answers from the stand-in commands.
    Timer {
        id: stepTimer
        interval: 400
        repeat: true
        onTriggered: {
            app.stepIndex += 1;
            if (app.stepIndex >= app.steps.length) {
                stepTimer.stop();
                console.log(app.failures === 0 ? "All page checks passed." : app.failures + " page check(s) failed.");
                Qt.exit(app.failures === 0 ? 0 : 1);
                return;
            }
            try {
                app.steps[app.stepIndex]();
            } catch (error) {
                app.failures += 1;
                console.log("  FAIL  step " + app.stepIndex + " stopped: " + error);
            }
        }
    }
}
