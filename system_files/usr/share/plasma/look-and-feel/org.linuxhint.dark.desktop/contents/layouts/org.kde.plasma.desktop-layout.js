// LinuxHint OS layout: one floating bar along the bottom of the screen with
// everything you click on in the middle.
//   (space) start menu, pinned apps and open windows (space) tray | clock

var pinnedApps = [
    "applications:org.kde.dolphin.desktop",
    "applications:org.mozilla.firefox.desktop",
    "applications:org.kde.discover.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
];

var panel = new Panel;
var panelScreen = panel.screen;

panel.location = "bottom";
// Lifted off the screen edge with rounded corners, and see-through so the
// wallpaper shows.
panel.floating = true;
panel.opacity = "translucent";
panel.height = 2 * Math.ceil(gridUnit * 2.75 / 2);

// Do not stretch the bar across the full width of ultra-wide screens.
var maximumAspectRatio = 21 / 9;
if (panel.formFactor === "horizontal") {
    var geo = screenGeometry(panelScreen);
    var maximumWidth = Math.ceil(geo.height * maximumAspectRatio);

    if (geo.width > maximumWidth) {
        panel.alignment = "center";
        panel.minimumLength = maximumWidth;
        panel.maximumLength = maximumWidth;
    }
}

// Two flexible spaces keep what is between them in the middle of the bar.
panel.addWidget("org.kde.plasma.panelspacer");
panel.addWidget("org.kde.plasma.kickoff");

var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", pinnedApps);

panel.addWidget("org.kde.plasma.panelspacer");

// Languages that need an input method get its panel widget, as in stock Plasma.
var inputMethodLanguages = ["as", "bn", "bo", "brx", "doi", "gu", "hi", "ja", "kn",
                            "ko", "kok", "ks", "lep", "mai", "ml", "mni", "mr", "ne",
                            "or", "pa", "sa", "sat", "sd", "si", "ta", "te", "th",
                            "ur", "vi", "zh_CN", "zh_TW"];
if (inputMethodLanguages.indexOf(languageId) != -1) {
    panel.addWidget("org.kde.plasma.kimpanel");
}

panel.addWidget("org.kde.plasma.systemtray");
panel.addWidget("org.kde.plasma.digitalclock");

// Use the picture wallpaper. The picture itself comes from "defaults".
var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    desktopsArray[j].wallpaperPlugin = "org.kde.image";
}
