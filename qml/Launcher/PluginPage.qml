import QtQuick
import QtWebEngine
import Launcher 1.0

/*!
    插件页：左侧二级导航（插件管理 / 插件市场 + 插件设置临时标签），右侧内容。

    插件来自 `launcher/plugins/<id>/plugin.json`（由宿主侧的 PluginStore 扫描）。
    点「设置」会在左侧导航里开一个**临时标签**，里面用 WebEngineView 载入插件的 HTML 设置页；
    标签右侧的 × 可以关掉它。
*/
Item {
    id: page

    property var app: null
    property bool active: false
    property int subIndex: 0

    // 已安装插件（PluginStore.listJson() 解析结果）
    property var plugins: []
    // 打开的临时标签：{ key, label, pluginId, url }
    property var tabs: []
    property string scanError: ""

    // 当前设置页的 URL（只有 subIndex >= 2 时有意义）
    property string webUrl: ""

    onActiveChanged: if (active) { refresh(); replaySidebar(); replayContent() }
    onSubIndexChanged: replayContent()
    Component.onCompleted: { refresh(); replaySidebar(); replayContent() }

    // ── 数据 ──────────────────────────────────────────────
    function refresh() {
        try {
            plugins = JSON.parse(Plugins.listJson())
            scanError = ""
        } catch (e) {
            plugins = []
            scanError = String(e)
        }
    }

    // 只更新「运行中」状态，不重建整个 model（避免列表重放动画）
    function refreshRunning() {
        var latest
        try {
            latest = JSON.parse(Plugins.listJson())
        } catch (e) {
            return
        }
        var changed = false
        var copy = plugins.slice()
        for (var i = 0; i < copy.length; ++i) {
            for (var j = 0; j < latest.length; ++j) {
                if (latest[j].id === copy[i].id && latest[j].running !== copy[i].running) {
                    copy[i] = latest[j]
                    changed = true
                    break
                }
            }
        }
        if (changed)
            plugins = copy
    }

    // 插件可能在首页被「一键启动」拉起，也可能自己退出——轮询保持状态同步
    Timer {
        running: page.active
        interval: 1200
        repeat: true
        onTriggered: page.refreshRunning()
    }

    property var sideItems: {
        var out = [
            { label: "插件管理", icon: "plugin" },
            { label: "插件市场", icon: "market" },
            { label: "自启动插件列表", icon: "play" }
        ]
        for (var i = 0; i < tabs.length; ++i)
            out.push({ label: tabs[i].label, icon: "settings", closable: true })
        return out
    }

    // ── 临时标签 ──────────────────────────────────────────
    function openSettings(plugin) {
        if (!plugin || !plugin.hasSettings)
            return

        // 已开过同一个插件的设置页，直接切过去
        for (var i = 0; i < tabs.length; ++i) {
            if (tabs[i].pluginId === plugin.id) {
                subIndex = 3 + i
                webUrl = tabs[i].url
                return
            }
        }

        var arr = tabs.slice()
        arr.push({
            "key": "settings:" + plugin.id,
            "label": plugin.settingsTitle + " · 设置",
            "pluginId": plugin.id,
            "url": Plugins.settingsUrl(plugin.id)
        })
        tabs = arr
        subIndex = 3 + arr.length - 1
        webUrl = arr[arr.length - 1].url
    }

    function closeTab(tabIndex) {
        if (tabIndex < 0 || tabIndex >= tabs.length)
            return
        var wasCurrent = (subIndex === 3 + tabIndex)
        var arr = tabs.slice()
        arr.splice(tabIndex, 1)
        tabs = arr

        if (wasCurrent)
            subIndex = 0
        else if (subIndex > 3 + tabIndex)
            subIndex -= 1

        if (tabs.length > 0 && subIndex >= 3)
            webUrl = tabs[subIndex - 3].url
    }

    function onSideSelected(index) {
        subIndex = index
        if (index >= 3 && tabs.length > index - 3)
            webUrl = tabs[index - 3].url
    }

    function onSideClosed(index) {
        if (index >= 3)
            closeTab(index - 3)
    }

    // ── 入场动画 ──────────────────────────────────────────
    function replaySidebar() {
        sidebar.replay()
    }

    function replayContent() {
        if (subIndex === 0) {
            managePop.restart()
            manageHeader.play()
            for (var i = 0; i < pluginList.count; ++i) {
                var it = pluginList.itemAtIndex(i)
                if (it && it.playReveal)
                    it.playReveal()
            }
        } else if (subIndex === 1) {
            marketPop.restart()
            marketHeader.play()
        } else if (subIndex === 2) {
            autostartPop.restart()
            autostartPage.refresh()
            autostartPage.replay()
        }
    }

    SequentialAnimation {
        id: managePop
        NumberAnimation {
            target: manage; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: autostartPop
        NumberAnimation {
            target: autostartPage; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: marketPop
        NumberAnimation {
            target: market; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    // ── 背景 ──────────────────────────────────────────────
    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/background.png")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    SideBar {
        id: sidebar
        height: parent.height
        items: page.sideItems
        currentIndex: page.subIndex
        onSelected: function (i) { page.onSideSelected(i) }
        onClosed: function (i) { page.onSideClosed(i) }
    }

    // ══════════ 插件管理 ══════════
    Item {
        id: manage
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 0 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 0 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Column {
            anchors.fill: parent
            spacing: 12

            Reveal {
                id: manageHeader
                index: 0
                width: parent.width
                height: 40
                enterX: 0
                enterY: Theme.revealOffsetY

                Item {
                    anchors.fill: parent

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: "插件管理"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: page.plugins.length + " 个已安装 · "
                                  + page.plugins.filter(function (p) { return p.running }).length + " 个运行中"
                            color: Theme.textOnDarkDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        PButton {
                            text: "刷新"
                            icon: "settings"
                            onClicked: page.refresh()
                        }
                    }
                }
            }

            // 空状态 / 扫描错误
            PCard {
                visible: page.plugins.length === 0
                width: parent.width
                height: 96
                padding: 18

                Column {
                    spacing: 6
                    Text {
                        text: page.scanError !== "" ? "插件清单读取失败" : "还没有安装任何插件"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: page.scanError !== ""
                              ? page.scanError
                              : "把插件目录放到 launcher/plugins/<插件 id>/，里面要有 plugin.json 与入口文件。"
                        color: Theme.textDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        width: manage.width - 60
                    }
                }
            }

            // 插件列表
            ListView {
                id: pluginList
                width: parent.width
                height: parent.height - 52
                visible: page.plugins.length > 0
                clip: true
                spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                model: page.plugins

                delegate: PCard {
                    id: pluginCard
                    required property var modelData
                    required property int index

                    width: pluginList.width
                    height: pluginCard.modelData.error !== "" ? 108 : 84
                    padding: 16

                    property real offsetY: Theme.revealOffsetY
                    opacity: 0
                    transform: Translate { y: pluginCard.offsetY }

                    function playReveal() {
                        enterAnim.stop()
                        opacity = 0
                        offsetY = Theme.revealOffsetY
                        enterAnim.start()
                    }

                    Component.onCompleted: playReveal()

                    SequentialAnimation {
                        id: enterAnim
                        PauseAnimation { duration: (1 + Math.min(pluginCard.index, 5)) * Theme.revealStepY }
                        ParallelAnimation {
                            NumberAnimation {
                                target: pluginCard; property: "opacity"; to: 1.0
                                duration: Theme.revealDuration; easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: pluginCard; property: "offsetY"; to: 0.0
                                duration: Theme.revealDuration; easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // 图标：有图用图，没有就用首字色块
                    Rectangle {
                        id: iconBox
                        width: 44
                        height: 44
                        radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accentPale

                        Image {
                            anchors.fill: parent
                            anchors.margins: 6
                            source: pluginCard.modelData.iconUrl
                            visible: pluginCard.modelData.iconUrl !== ""
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: pluginCard.modelData.iconUrl === ""
                            text: pluginCard.modelData.name.substring(0, 1)
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                    }

                    Column {
                        anchors.left: iconBox.right
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Row {
                            spacing: 8

                            Text {
                                text: pluginCard.modelData.name
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Rectangle {
                                visible: pluginCard.modelData.version !== ""
                                width: verText.implicitWidth + 12
                                height: 17
                                radius: 4
                                color: Theme.surfaceSunken
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    id: verText
                                    anchors.centerIn: parent
                                    text: "v" + pluginCard.modelData.version
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                text: pluginCard.modelData.author
                                visible: pluginCard.modelData.author !== ""
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Text {
                            width: pluginCard.width - 260
                            text: pluginCard.modelData.description
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: pluginCard.modelData.error !== ""
                            text: "⚠ " + pluginCard.modelData.error
                            color: Theme.error
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Row {
                            spacing: 5
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: pluginCard.modelData.running ? Theme.ok : Theme.textFaint
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: pluginCard.modelData.running ? "运行中" : "未运行"
                                color: pluginCard.modelData.running ? Theme.ok : Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        PButton {
                            anchors.verticalCenter: parent.verticalCenter
                            text: pluginCard.modelData.running ? "停止" : "打开"
                            enabled: pluginCard.modelData.error === ""
                            onClicked: {
                                if (pluginCard.modelData.running)
                                    Plugins.stopPlugin(pluginCard.modelData.id)
                                else
                                    Plugins.runPlugin(pluginCard.modelData.id)
                                page.refresh()
                            }
                        }

                        PButton {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "设置"
                            enabled: pluginCard.modelData.hasSettings
                                     || pluginCard.modelData.nativeSettings
                            onClicked: {
                                if (pluginCard.modelData.nativeSettings) {
                                    // 独立设置页：只跑插件的设置入口（如 --settings）
                                    Plugins.openNativeSettings(pluginCard.modelData.id)
                                    page.refresh()
                                } else {
                                    page.openSettings(pluginCard.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ══════════ 插件市场（接 Cloudflare R2）══════════
    Item {
        id: market
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 1 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 1 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // 市场状态（上下文属性不能直接在绑定里读，先搬进本地属性）
        property bool mLoading: false
        property string mError: ""
        property var mPlugins: []

        function syncMarket() {
            var s
            try {
                s = JSON.parse(Market.stateJson)
            } catch (e) {
                return
            }
            mLoading = s.loading === true
            mError = s.error || ""
            mPlugins = s.plugins || []
        }

        Timer {
            interval: 400
            repeat: true
            running: page.subIndex === 1
            onTriggered: market.syncMarket()
        }

        Component.onCompleted: {
            Market.refresh()
            syncMarket()
        }

        Column {
            anchors.fill: parent
            spacing: 12

            Reveal {
                id: marketHeader
                index: 0
                width: parent.width
                height: 40
                enterX: 0
                enterY: Theme.revealOffsetY

                Item {
                    anchors.fill: parent

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "插件市场"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: market.mError !== ""
                                  ? market.mError
                                  : (market.mLoading ? "正在拉取插件列表…"
                                                     : market.mPlugins.length + " 个插件 · 来自 dl.raspiserve.top")
                            color: market.mError !== "" ? "#FFD8D2" : Theme.textOnDarkDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    PButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "刷新"
                        enabled: !market.mLoading
                        onClicked: Market.refresh()
                    }
                }
            }

            Grid {
                id: marketGrid
                width: parent.width
                columns: 2
                spacing: 12

                Repeater {
                    model: market.mPlugins

                    delegate: PCard {
                        id: marketCard
                        required property var modelData

                        width: (marketGrid.width - 12) / 2
                        height: 132
                        padding: 14

                        Column {
                            width: parent.width
                            spacing: 6

                            Row {
                                width: parent.width
                                spacing: 8

                                Text {
                                    width: parent.width - versionText.width - 16
                                    text: marketCard.modelData.name
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    id: versionText
                                    text: "v" + marketCard.modelData.version
                                    color: Theme.textFaint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                width: parent.width
                                text: marketCard.modelData.summary
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Item { width: 1; height: 4 }

                            Row {
                                width: parent.width
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: marketCard.modelData.installed !== ""
                                          ? (marketCard.modelData.update
                                             ? "已装 v" + marketCard.modelData.installed + " · 可更新"
                                             : "已安装")
                                          : "未安装"
                                    color: marketCard.modelData.update ? Theme.accent : Theme.textFaint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }
                        }

                        PButton {
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            height: 28
                            paddingH: 14
                            text: marketCard.modelData.update
                                  ? "更新"
                                  : (marketCard.modelData.installed !== "" ? "已安装" : "安装")
                            enabled: (marketCard.modelData.status === ""
                                      || marketCard.modelData.status === "已安装")
                                     && (marketCard.modelData.update
                                         || marketCard.modelData.installed === "")
                            onClicked: {
                                Market.install(marketCard.modelData.id)
                                market.syncMarket()
                            }
                        }

                        Text {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.rightMargin: 76
                            anchors.bottomMargin: 4
                            text: marketCard.modelData.status
                            color: marketCard.modelData.status.indexOf("失败") === 0
                                   ? Theme.error : Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            Item { width: 1; height: 1 }
        }
    }


    // ══════════ 自启动插件列表 ══════════
    AutostartPage {
        id: autostartPage
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        plugins: page.plugins
        active: page.subIndex === 2
        opacity: page.subIndex === 2 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 2 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    // ══════════ 插件设置页（HTML，临时标签）══════════
    Loader {
        id: webLoader
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        active: page.subIndex >= 3
        visible: active
        z: page.subIndex >= 3 ? 2 : 1

        sourceComponent: Component {
            WebEngineView {
                id: webView
                anchors.fill: parent
                backgroundColor: "#F4F6F8"

                // 设置页由宿主的 csh:// 协议托管，页面与接口同源
                url: page.webUrl

                Connections {
                    target: page
                    function onWebUrlChanged() {
                        if (page.webUrl !== "" && webView.url != page.webUrl)
                            webView.url = page.webUrl
                    }
                }

                // 插件设置页的 console 转发到启动器 stderr，方便插件作者排错
                onJavaScriptConsoleMessage: function (level, message, lineNumber, sourceID) {
                    console.log("[plugin-js:" + level + "] " + message + "  @" + sourceID + ":" + lineNumber)
                }
            }
        }
    }
}
