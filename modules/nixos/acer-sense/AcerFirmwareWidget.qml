import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    readonly property var powerLabels: ({
        "low-power": "Eco",
        "quiet": "Quiet",
        "balanced": "Balanced",
        "balanced-performance": "Performance",
        "performance": "Turbo"
    })
    readonly property var fanLabels: ({
        "auto": "Auto",
        "quiet": "Quiet (40%)",
        "max": "Max"
    })
    property string powerProfile: ""
    property var powerChoices: []
    property string fanMode: ""
    readonly property bool controlsAvailable: powerChoices.length > 0

    pillIcon: "mode_fan"
    pillText: powerLabels[powerProfile] || "Acer"
    popoutWidth: 320

    function select(action, labels, label) {
        const value = Object.keys(labels).find(key => labels[key] === label);
        if (!value || setter.running)
            return;
        setter.command = ["sudo", "-n", "/usr/local/bin/acer-ctl", action, value];
        setter.running = true;
    }

    Process {
        id: reader
        command: ["acer-ctl", "firmware-status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.powerProfile = (lines[0] || "").trim();
                root.powerChoices = (lines[1] || "").trim().split(/\s+/).filter(key => root.powerLabels[key]);
                root.fanMode = (lines[2] || "").trim();
            }
        }
    }

    Process {
        id: setter
        stderr: StdioCollector { id: setterError }
        onExited: code => {
            if (code !== 0)
                ToastService.showError("Couldn't change Acer settings", setterError.text.trim());
            reader.running = true;
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            if (!setter.running && !reader.running)
                reader.running = true;
        }
    }

    popoutContent: Component {
        Column {
            width: parent ? parent.width : root.popoutWidth
            spacing: Theme.spacingM

            StyledText {
                width: parent.width
                visible: !root.controlsAvailable
                wrapMode: Text.WordWrap
                text: "Acer firmware controls are unavailable in this boot."
            }

            DankDropdown {
                width: parent.width
                visible: root.controlsAvailable
                enabled: !setter.running
                text: "Power profile"
                options: root.powerChoices.map(key => root.powerLabels[key])
                currentValue: root.powerLabels[root.powerProfile] || ""
                onValueChanged: label => root.select("firmware-profile", root.powerLabels, label)
            }

            DankDropdown {
                width: parent.width
                visible: root.controlsAvailable
                enabled: !setter.running
                text: "Fans"
                options: Object.values(root.fanLabels)
                currentValue: root.fanLabels[root.fanMode] || ""
                onValueChanged: label => root.select("firmware-fan", root.fanLabels, label)
            }
        }
    }
}
