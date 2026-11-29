
import QtQuick
import QtQuick.Effects
import "../../services" as Services

Item {
    id: root

    property url source
    property int sourceSize: 128

    // Expose Image status untuk fallback di Launcher dan Dock.
    readonly property alias status: originalIcon.status

    readonly property color tintColor: {
        if (!Services.Config)
            return "#ffffff"

        return Services.Config.themeMode === "light"
            ? Services.Config.matugenLightPrimary
            : Services.Config.matugenDarkPrimary
    }

    readonly property bool tintEnabled:
        Services.Config ? Services.Config.iconTintEnabled : false

    // readonly property bool tintEnabled: true

    readonly property real tintIntensity:
        Services.Config ? Services.Config.iconTintIntensity : 0.85

    implicitWidth: 48
    implicitHeight: 48

    visible: originalIcon.status === Image.Ready
        && originalIcon.source.toString().length > 0

    Image {
        id: originalIcon

        anchors.fill: parent
        source: root.source

        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true

        sourceSize: Qt.size(root.sourceSize, root.sourceSize)

        visible: false
    }

    MultiEffect {
        anchors.fill: originalIcon
        source: originalIcon

        colorization: root.tintEnabled
            ? root.tintIntensity
            : 0.0

        colorizationColor: root.tintColor

        saturation: 0.0

        Behavior on colorizationColor {
            ColorAnimation {
                duration: 300
                easing.type: Easing.OutCubic
            }
        }

        visible: originalIcon.status === Image.Ready
    }
}
