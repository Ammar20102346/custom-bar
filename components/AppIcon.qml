pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.services
import "Vectors.js" as Vectors

// Custom vector icon (24x24 path set scaled into a square item, exactly
// centred) tinted with a Pywal-derived colour.
Item {
    id: root

    property string name: "power"
    property color tone: Colors.foreground
    property real size: 20
    readonly property var paths: Vectors.spec(root.name)

    implicitWidth: size
    implicitHeight: size

    Repeater {
        model: root.paths

        delegate: Shape {
            id: shape
            required property var modelData

            width: 24
            height: 24
            anchors.centerIn: parent
            scale: root.size / 24
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: shape.modelData.fill === true
                    ? "transparent"
                    : Colors.withAlpha(root.tone, shape.modelData.opacity)
                fillColor: shape.modelData.fill === true
                    ? Colors.withAlpha(root.tone, shape.modelData.opacity)
                    : "transparent"
                strokeWidth: shape.modelData.width !== undefined ? shape.modelData.width : 1.9
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: shape.modelData.d }
            }
        }
    }
}
