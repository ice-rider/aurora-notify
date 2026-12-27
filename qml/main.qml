import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.layershell as LayerShell
import org.kde.kirigami as Kirigami
import io.github.auroranotify

Window {
    id: root
    width: 390
    height: Math.max(1, cardsColumn.implicitHeight + 20)
    visible: cardsModel.count > 0
    color: "transparent"
    flags: Qt.FramelessWindowHint
    title: "Aurora Notify"

    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.scope: "aurora-notify"
    LayerShell.Window.keyboardInteractivity: root.replyFocusNeeded
        ? LayerShell.Window.KeyboardInteractivityOnDemand
        : LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.activateOnShow: false

    property var openReplies: ({})
    property bool replyFocusNeeded: false
    readonly property string themeName: {
        const argument = Qt.application.arguments.find(arg => arg.startsWith("--theme="))
        return argument ? argument.substring(8) : "aurora"
    }
    readonly property bool lightTheme: themeName === "frost" || themeName === "paper"
    readonly property color foreground: themeName === "frost" ? "#17213b" : themeName === "paper" ? "#302b29" : "#f6f7fc"
    readonly property color muted: themeName === "frost" ? "#52617b" : themeName === "paper" ? "#756d67" : "#a5aac1"
    readonly property color topColor: themeName === "frost" ? "#f9fbff" : themeName === "paper" ? "#fffdf7" : themeName === "neon" ? "#101827" : "#292d40"
    readonly property color bottomColor: themeName === "frost" ? "#e9effb" : themeName === "paper" ? "#f4eee5" : themeName === "neon" ? "#08101d" : "#171b29"
    readonly property color buttonText: lightTheme ? "#ffffff" : "#171529"

    NotificationBridge { id: bridge }
    ListModel { id: cardsModel; dynamicRoles: true }

    function removeCard(id) {
        delete openReplies[id]
        replyFocusNeeded = Object.values(openReplies).some(Boolean)
        for (let i = 0; i < cardsModel.count; i++) {
            if (cardsModel.get(i).nid === id) {
                cardsModel.remove(i)
                return
            }
        }
    }

    function setReplyOpen(id, value) {
        openReplies[id] = value
        replyFocusNeeded = Object.values(openReplies).some(Boolean)
    }

    function addCard(incoming) {
        let oldIndex = -1
        for (let i = 0; i < cardsModel.count; i++) {
            if (cardsModel.get(i).nid === incoming.id) { oldIndex = i; break }
        }
        if (oldIndex >= 0) {
            cardsModel.setProperty(oldIndex, "payloadJson", JSON.stringify(incoming))
            if (oldIndex > 0) cardsModel.move(oldIndex, 0, 1)
        } else {
            cardsModel.insert(0, { nid: incoming.id, payloadJson: JSON.stringify(incoming) })
        }
        while (cardsModel.count > 5) {
            let removeIndex = cardsModel.count - 1
            while (removeIndex >= 0 && openReplies[cardsModel.get(removeIndex).nid]) removeIndex--
            if (removeIndex < 0) removeIndex = 0
            const oldId = cardsModel.get(removeIndex).nid
            bridge.expireNotification(oldId)
            cardsModel.remove(removeIndex)
            delete openReplies[oldId]
            replyFocusNeeded = Object.values(openReplies).some(Boolean)
        }
    }

    function receiveEvents() {
        const batch = JSON.parse(bridge.takeEvents())
        for (const event of batch) {
            if (event.kind === "show") {
                addCard(event.data)
            } else if (event.kind === "remove") {
                removeCard(event.data)
            }
        }
    }

    Timer { interval: 70; running: true; repeat: true; onTriggered: root.receiveEvents() }

    Timer {
        interval: 350
        running: Qt.application.arguments.includes("--preview-focus-test")
        repeat: false
        onTriggered: {
            for (let i = 0; i < cardsRepeater.count; i++) {
                const item = cardsRepeater.itemAt(i)
                if (item && item.nid === 2) {
                    item.replyOpen = true
                    item.draftText = "Черновик не пропал"
                    item.focusDraft()
                    break
                }
            }
            root.addCard({id: 6, app: "Система", icon: "dialog-information", title: "Ещё одно уведомление", body: "Пришло, пока печатали ответ.", actions: [], urgency: 1, timeout: 0, has_default: false, reply_placeholder: "", reply_submit: ""})
            for (let i = 0; i < cardsRepeater.count; i++) {
                const item = cardsRepeater.itemAt(i)
                if (item && item.nid === 2) console.log("focus-test", item.draftText, item.draftHasFocus)
            }
        }
    }

    Timer {
        interval: 900
        running: Qt.application.arguments.some(arg => arg.startsWith("--screenshot="))
        repeat: false
        onTriggered: {
            const argument = Qt.application.arguments.find(arg => arg.startsWith("--screenshot="))
            cardsColumn.grabToImage(image => image.saveToFile(argument.substring(13)))
        }
    }

    Column {
        id: cardsColumn
        x: 8
        y: 8
        width: root.width - 16
        spacing: 7

        Repeater {
            id: cardsRepeater
            model: cardsModel

            Item {
                id: card
                required property string payloadJson
                required property int nid
                readonly property var note: JSON.parse(payloadJson)
                property bool replyOpen: note.id === 2 && Qt.application.arguments.includes("--preview-reply")
                onReplyOpenChanged: root.setReplyOpen(nid, replyOpen)
                property bool closing: false
                property alias draftText: replyInput.text
                readonly property bool draftHasFocus: replyInput.activeFocus
                function focusDraft() { replyInput.forceActiveFocus() }
                readonly property color accent: root.themeName === "frost" ? (note.urgency === 2 ? "#dd774c" : note.urgency === 0 ? "#168d83" : "#6256be") : root.themeName === "paper" ? (note.urgency === 2 ? "#bd6b40" : note.urgency === 0 ? "#5c8976" : "#946783") : root.themeName === "neon" ? (note.urgency === 2 ? "#ff8e63" : note.urgency === 0 ? "#41e4c3" : "#7cbaff") : (note.urgency === 2 ? "#ffb476" : note.urgency === 0 ? "#74d9c5" : "#b3a5ff")
                width: cardsColumn.width
                height: mainBody.implicitHeight + 22
                opacity: 0
                scale: 0.96

                function submitReply() {
                    const answer = replyInput.text.trim()
                    if (!answer) return
                    bridge.sendReply(note.id, answer)
                    closeAfterClick()
                }

                function closeAfterClick() {
                    if (closing) return
                    closing = true
                    clickCloseTimer.start()
                }

                Timer {
                    id: clickCloseTimer
                    interval: 180
                    repeat: false
                    onTriggered: root.removeCard(card.note.id)
                }

                Component.onCompleted: intro.start()
                ParallelAnimation {
                    id: intro
                    NumberAnimation { target: card; property: "opacity"; to: 1; duration: 230; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; property: "scale"; to: 1; duration: 280; easing.type: Easing.OutBack }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 21
                    color: root.lightTheme ? "#8995aa" : "#050713"
                    opacity: root.lightTheme ? 0.18 : 0.35
                    y: 4
                }
                Rectangle {
                    anchors.fill: parent
                    radius: root.themeName === "paper" ? 13 : root.themeName === "neon" ? 12 : 17
                    color: root.bottomColor
                    border.width: 1
                    border.color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, root.themeName === "neon" ? 0.65 : 0.30)
                    gradient: Gradient {
                        GradientStop { position: 0; color: root.topColor }
                        GradientStop { position: 1; color: root.bottomColor }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: card.note.has_default
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            bridge.invokeAction(card.note.id, "default")
                            card.closeAfterClick()
                        }
                    }
                }
                Column {
                    id: mainBody
                    x: 14; y: 11
                    width: parent.width - 28
                    spacing: 7

                    RowLayout {
                        width: parent.width
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: root.themeName === "paper" ? 7 : 10
                            color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.13)
                            border.color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.22)
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 19; height: 19
                                source: card.note.icon || "dialog-information"
                                color: card.accent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: root.themeName === "neon" ? (card.note.app || "Приложение").toUpperCase() : (card.note.app || "Приложение")
                                color: card.accent
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: root.themeName === "neon" ? 1.1 : 0.4
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                            }
                            Text {
                                text: card.note.title || "Уведомление"
                                color: root.foreground
                                font.pixelSize: root.themeName === "neon" ? 15 : 14
                                font.weight: Font.DemiBold
                                font.family: root.themeName === "paper" ? "Noto Serif" : "Noto Sans"
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 8
                            color: closeArea.containsMouse ? (root.lightTheme ? "#dce2ed" : "#3b4056") : (root.lightTheme ? "#e5e9f1" : "#303449")
                            Text { anchors.centerIn: parent; text: "×"; color: root.muted; font.pixelSize: 18; font.weight: Font.Light }
                            MouseArea {
                                id: closeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    bridge.dismissNotification(card.note.id)
                                    card.closeAfterClick()
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        visible: text.length > 0
                        text: card.note.body || ""
                        color: root.muted
                        font.pixelSize: 12
                        lineHeight: 1.12
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Row {
                        visible: card.note.actions.length > 0
                        spacing: 6
                        Repeater {
                            model: card.note.actions
                            Rectangle {
                                id: actionButton
                                required property var modelData
                                required property int index
                                width: Math.max(68, actionText.implicitWidth + 21)
                                height: 25
                                radius: root.themeName === "paper" ? 6 : 8
                                color: actionMouse.containsMouse ? (index === 0 ? card.accent : (root.lightTheme ? "#dce2ed" : "#454a62")) : (index === 0 ? card.accent : (root.lightTheme ? "#e6eaf1" : "#33384d"))
                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: actionButton.modelData.label
                                    color: actionButton.index === 0 ? root.buttonText : root.foreground
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }
                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (actionButton.modelData.key === "inline-reply") {
                                            card.replyOpen = !card.replyOpen
                                            if (card.replyOpen) Qt.callLater(() => replyInput.forceActiveFocus())
                                        } else {
                                            bridge.invokeAction(card.note.id, actionButton.modelData.key)
                                            card.closeAfterClick()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 32
                        visible: card.replyOpen
                        radius: 8
                        color: root.lightTheme ? "#ffffff" : "#101521"
                        border.color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.45)

                        Text {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: replyInput.text.length === 0
                            text: card.note.reply_placeholder || "Написать ответ…"
                            color: root.muted
                            font.pixelSize: 11
                        }
                        TextInput {
                            id: replyInput
                            x: 10; y: 7
                            width: parent.width - sendButton.width - 30
                            height: 20
                            color: root.foreground
                            font.pixelSize: 12
                            clip: true
                            onAccepted: card.submitReply()
                            Keys.onEscapePressed: card.replyOpen = false
                        }
                        Rectangle {
                            id: sendButton
                            width: 75; height: 26
                            x: parent.width - width - 3
                            y: 3
                            radius: 6
                            color: card.accent
                            Text {
                                anchors.centerIn: parent
                                text: card.note.reply_submit || "Отправить"
                                color: root.buttonText
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: card.submitReply()
                            }
                        }
                    }
                }

                Timer {
                    interval: card.note.timeout > 0 ? card.note.timeout : 2147483647
                    running: card.note.timeout > 0 && !card.replyOpen && !hover.hovered
                    onTriggered: {
                        bridge.expireNotification(card.note.id)
                        root.removeCard(card.note.id)
                    }
                }
                HoverHandler { id: hover }
            }
        }
    }
}
