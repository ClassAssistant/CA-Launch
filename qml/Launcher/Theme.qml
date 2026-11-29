pragma Singleton
import QtQuick

/*!
    主题：颜色取自 PCL 的截图与源码（Application.xaml 的颜色表 + 截图取样）。
    标题栏渐变：中 #1378DC、两端 #106AC4（对截图逐像素采样得到）。
*/
QtObject {
    id: theme

    // ── 主色 ──────────────────────────────────────────────────
    property color accent: "#1370F3"                 // PCL ColorBrush3
    readonly property color accentDark: "#0B5BCB"    // PCL ColorBrush2
    readonly property color accentLight: "#4890F5"   // PCL ColorBrush4
    readonly property color accentPale: "#EAF2FE"    // PCL ColorBrush8
    readonly property color accentPaleStrong: "#D5E6FD"  // PCL ColorBrush6
    readonly property color accentText: "#FFFFFF"

    // 标题栏横向渐变（两端 → 中间）
    readonly property color titleEdge: "#106AC4"
    readonly property color titleCenter: "#1378DC"

    // ── 中性色 ────────────────────────────────────────────────
    readonly property color windowBg: "#FFFFFF"
    readonly property color surface: "#FFFFFF"
    readonly property color surfaceAlt: "#F6F8FB"
    readonly property color surfaceSunken: "#EEF2F7"
    readonly property color border: "#E3E8EF"
    readonly property color divider: "#EDF1F6"

    // 压在背景图上的左侧面板：90% 白 —— 每个页面左侧都是这一档半透明
    readonly property color panelOverImage: "#E6FFFFFF"
    readonly property color sidebarOverImage: "#E6FFFFFF"

    readonly property color text: "#2B3038"
    readonly property color textDim: "#6B7280"
    readonly property color textFaint: "#9AA3AF"
    readonly property color textOnDark: "#FFFFFF"
    readonly property color textOnDarkDim: "#D8E6FF"

    // ── 状态色 ────────────────────────────────────────────────
    readonly property color ok: "#2FA36B"
    readonly property color warn: "#E0A030"
    readonly property color error: "#E0524A"

    // ── 尺寸 ──────────────────────────────────────────────────
    readonly property int radiusWindow: 12
    readonly property int radiusCard: 8
    readonly property int radiusButton: 6
    readonly property int titleBarHeight: 48
    readonly property int launchPanelWidth: 336
    readonly property int sidebarWidth: 176
    readonly property int shadowMargin: 10

    // ── 节奏 ──────────────────────────────────────────────────
    readonly property int durFast: 120
    readonly property int durBase: 200
    readonly property int durSlow: 320

    // 入场动画（PCL 的 AniEaseOutFluent 接近 OutCubic）
    readonly property int revealDuration: 280
    readonly property int revealStepX: 55      // 左侧逐条
    readonly property int revealStepY: 50      // 内容逐条
    readonly property real revealOffsetX: 18
    readonly property real revealOffsetY: 14

    readonly property string fontFamily: "Microsoft YaHei UI"
}
