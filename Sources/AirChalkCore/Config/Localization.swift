import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case en
    case zhHans = "zh-Hans"
}

public enum L10n {
    private static let lock = NSLock()
    private static var _overrideLanguage: AppLanguage?

    public static var overrideLanguage: AppLanguage? {
        get { lock.withLock { _overrideLanguage } }
        set { lock.withLock { _overrideLanguage = newValue } }
    }

    public static var activeLanguage: AppLanguage {
        if let forced = overrideLanguage { return forced }
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh") {
            return .zhHans
        }
        return .en
    }

    public static func text(_ key: String) -> String {
        switch activeLanguage {
        case .en:
            return enTable[key] ?? key
        case .zhHans:
            return zhTable[key] ?? enTable[key] ?? key
        }
    }

    public static var allKeys: [String] { Array(enTable.keys).sorted() }

    public static func hasTranslation(for key: String, language: AppLanguage) -> Bool {
        switch language {
        case .en: return enTable[key] != nil
        case .zhHans: return zhTable[key] != nil
        }
    }

    private static let enTable: [String: String] = [
        "menu.draw": "Draw on Screen",
        "menu.stop_draw": "Stop Screen Drawing",
        "menu.hide_controls": "Hide Drawing Controls",
        "menu.show_controls": "Show Drawing Controls",
        "menu.halo_on": "Highlight Cursor",
        "menu.halo_off": "Turn Off Cursor Highlight",
        "menu.beam_on": "Spotlight Cursor",
        "menu.beam_off": "Turn Off Spotlight",
        "menu.loupe_on": "Zoom Cursor",
        "menu.loupe_off": "Turn Off Zoom",
        "menu.save_snapshot": "Save Screenshot",
        "menu.copy_snapshot": "Copy Screenshot to Clipboard",
        "menu.shortcuts": "Drawing Shortcuts…",
        "menu.settings": "Settings…",
        "menu.tour": "Welcome Tour…",
        "menu.quit": "Quit AirChalk",
        "tab.general": "General",
        "tab.drawing": "Drawing",
        "tab.pointer": "Pointer",
        "tab.shortcuts": "Shortcuts",
        "tab.about": "About",
        "palette.drag": "Drag toolbar",
        "palette.gradient": "Random Gradient",
        "palette.erase": "Erase All / Selection",
        "palette.stop": "Stop Drawing",
        "cheatsheet.title": "AirChalk Shortcuts",
        "settings.title": "AirChalk Settings",
        "banner.highlighter_on": "Highlighter ON",
        "banner.highlighter_off": "Highlighter OFF",
        "banner.touch_on": "Touch Draw ON",
        "banner.touch_off": "Touch Draw OFF",
        "banner.fullscreen_zoom_on": "Full Screen Zoom enabled",
        "banner.fullscreen_zoom_off": "Windowed Zoom enabled",
        "onboarding.title": "Welcome to AirChalk",
        "onboarding.cta": "Get Started",
        "onboarding.bullet1": "Draw freehand strokes, arrows, shapes, and text over any app or fullscreen slide.",
        "onboarding.bullet2": "Highlight, spotlight, or magnify around your cursor with ScreenCaptureKit.",
        "onboarding.bullet3": "Use the menu bar icon or global shortcuts (⌃⌥A, ⌃⌥H, ⌃⌥S, ⌃⌥Z) anytime.",
        "shortcuts.clear_global": "Clear Global",
        "shortcuts.clear_cursor": "Clear Cursor",
        "shortcuts.clear_board": "Clear Drawing",
        "shortcuts.reset_all": "Reset All to Default"
    ]

    private static let zhTable: [String: String] = [
        "menu.draw": "开始屏幕标注",
        "menu.stop_draw": "停止屏幕标注",
        "menu.hide_controls": "隐藏标注工具条",
        "menu.show_controls": "显示标注工具条",
        "menu.halo_on": "高亮光标",
        "menu.halo_off": "关闭光标高亮",
        "menu.beam_on": "聚焦光标（聚光灯）",
        "menu.beam_off": "关闭聚光灯",
        "menu.loupe_on": "放大镜光标",
        "menu.loupe_off": "关闭光标放大",
        "menu.save_snapshot": "保存屏幕截图",
        "menu.copy_snapshot": "复制截图到剪贴板",
        "menu.shortcuts": "标注快捷键速查…",
        "menu.settings": "偏好设置…",
        "menu.tour": "欢迎导览…",
        "menu.quit": "退出 AirChalk",
        "tab.general": "通用",
        "tab.drawing": "标注",
        "tab.pointer": "光标",
        "tab.shortcuts": "快捷键",
        "tab.about": "关于",
        "palette.drag": "拖拽移动工具条",
        "palette.gradient": "随机渐变画笔",
        "palette.erase": "擦除选区 / 清屏",
        "palette.stop": "退出屏幕标注",
        "cheatsheet.title": "AirChalk 快捷键",
        "settings.title": "AirChalk 设置",
        "banner.highlighter_on": "荧光笔已开启",
        "banner.highlighter_off": "荧光笔已关闭",
        "banner.touch_on": "触控绘图已开启",
        "banner.touch_off": "触控绘图已关闭",
        "banner.fullscreen_zoom_on": "已切换为全屏缩放",
        "banner.fullscreen_zoom_off": "已切换为窗口缩放",
        "onboarding.title": "欢迎使用 AirChalk",
        "onboarding.cta": "开始使用",
        "onboarding.bullet1": "在任意应用或全屏演示文稿之上自由手绘、画箭头、图形与文字批注。",
        "onboarding.bullet2": "开启光标高亮、全屏聚光灯与基于 ScreenCaptureKit 的实时放大镜。",
        "onboarding.bullet3": "随时通过顶部菜单栏图标或全局快捷键（⌃⌥A、⌃⌥H、⌃⌥S、⌃⌥Z）唤起。",
        "shortcuts.clear_global": "清空全局",
        "shortcuts.clear_cursor": "清空光标",
        "shortcuts.clear_board": "清空标注",
        "shortcuts.reset_all": "恢复默认快捷键"
    ]
}
