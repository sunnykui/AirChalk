import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case en
    case zhHans = "zh-Hans"
}

public enum LanguagePreference: String, CaseIterable, Codable, Sendable {
    case system = "system"
    case en = "en"
    case zhHans = "zh-Hans"

    public var label: String {
        switch self {
        case .system: return L10n.text("lang.system")
        case .en: return "English"
        case .zhHans: return "简体中文"
        }
    }

    public var appLanguage: AppLanguage? {
        switch self {
        case .system: return nil
        case .en: return .en
        case .zhHans: return .zhHans
        }
    }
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
        "banner.weight_digit": "Line weight: %d pt",
        "banner.weight": "Line weight: %d pt",
        "banner.copied": "Copied %d item(s)",
        "banner.interactive": "Interactive Mode active. Hold %@ to draw on screen.",
        "banner.zoom_size": "Zoom size: %d pt",
        "banner.spot_size": "Spotlight size: %d pt",
        "banner.halo_size": "Highlight size: %d pt",
        "banner.zoom_level": "Zoom level: %.2fx",
        "banner.mute": "Don't show again",
        "note.placeholder": "Type note…",
        "rec.press": "Press keys…",
        "rec.record": "Record",
        "snap.no_permission": "Unable to capture screen. Check Screen Recording permission.",
        "snap.saved": "Saved snapshot to %@",
        "snap.failed": "Failed to save snapshot.",
        "snap.copied": "Snapshot copied to clipboard.",
        "snap.choose_title": "Choose Folder for AirChalk Snapshots",
        "tip.shift": "• Hold ⇧ while drawing: straight line / square / circle",
        "tip.option": "• Hold ⌥ while drawing rect/circle: semi-transparent fill",
        "tip.control": "• Hold ⌃ while drawing: toggle auto-fade",
        "tip.command": "• Hold ⌘ to select; then Delete, arrows, ⌘C/⌘V or drag act on the selection",
        "tip.esc": "• Esc: finish text, clear selection, then exit",
        // Language
        "lang.system": "Follow System",
        "lang.label": "Interface Language",

        // Menus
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
        "menu.check_updates": "Check for Updates…",
        "menu.quit": "Quit AirChalk",
        "menu.window": "Window",
        "menu.close": "Close",

        // Tabs & Windows
        "tab.general": "General",
        "tab.drawing": "Drawing",
        "tab.pointer": "Pointer",
        "tab.shortcuts": "Shortcuts",
        "tab.about": "About",
        "cheatsheet.title": "AirChalk Shortcuts",
        "settings.title": "AirChalk Settings",
        "onboarding.title": "Welcome to AirChalk",
        "onboarding.cta": "Get Started",
        "onboarding.bullet1": "Draw freehand strokes, arrows, shapes, numbered stamps, and text over any app.",
        "onboarding.bullet2": "Highlight, spotlight, or magnify around your cursor with ScreenCaptureKit.",
        "onboarding.bullet3": "Use the menu bar icon or global shortcuts (⌃⌥A, ⌃⌥H, ⌃⌥S, ⌃⌥Z) anytime.",

        // Tools
        "tool.freehand": "Freehand",
        "tool.arrow": "Arrow",
        "tool.rectangle": "Rectangle",
        "tool.circle": "Circle",
        "tool.stamp": "Numbered Stamp",
        "tool.note": "Text",

        // Floating Palette
        "palette.drag": "Drag toolbar",
        "palette.swatch": "Favorite Color %d",
        "palette.gradient": "Random Gradient",
        "palette.weight": "Cycle Line Weight Preset",
        "palette.highlighter": "Highlighter",
        "palette.backdrop": "Cycle Whiteboard / Blackboard / Glass",
        "palette.undo": "Undo",
        "palette.redo": "Redo",
        "palette.snapshot": "Save Screenshot",
        "palette.erase": "Erase Selection / All",
        "palette.stop": "Stop Drawing (Esc)",

        // Banners
        "banner.highlighter_on": "Highlighter ON",
        "banner.highlighter_off": "Highlighter OFF",
        "banner.touch_on": "Touch Draw ON",
        "banner.touch_off": "Touch Draw OFF",
        "banner.backdrop_off": "Overlay Transparent",
        "banner.backdrop_whiteboard": "Whiteboard Mode",
        "banner.backdrop_blackboard": "Blackboard Mode",
        "banner.backdrop_frosted": "Frosted Glass Mode",
        "banner.fullscreen_zoom_on": "Full Screen Zoom enabled",
        "banner.fullscreen_zoom_off": "Windowed Zoom enabled",

        // Enum Labels
        "geometry.circle": "Circle",
        "geometry.squircle": "Squircle",
        "geometry.diamond": "Diamond",
        "ring.none": "None",
        "ring.solid": "Solid",
        "ring.dashed": "Dashed",
        "click.none": "None",
        "click.scale": "Scale",
        "click.spin": "Rotate",

        // Settings — General
        "sec.app": "App",
        "sec.interaction": "Interaction Mode",
        "sec.screenshots": "Screenshots",
        "sec.reset": "Reset",
        "set.launch_login": "Start AirChalk at login",
        "set.show_menubar": "Show menu bar icon",
        "set.show_dock": "Show Dock icon",
        "set.halo_login": "Enable cursor highlight at login",
        "set.passthrough_first": "Interact with apps by default while annotating",
        "set.passthrough_key": "Trigger key",
        "set.passthrough_hint": "Hold the trigger key to temporarily toggle between drawing and clicking through.",
        "set.save_folder": "Save Folder",
        "set.choose_folder": "Choose…",
        "set.capture_sound": "Play camera shutter sound on capture",
        "set.reset_all": "Reset All Settings…",
        "set.reset_confirm": "Reset All Settings?",
        "set.reset_msg": "All preferences and shortcuts will return to their defaults.",
        "set.cancel": "Cancel",
        "set.confirm_reset": "Reset",

        // Settings — Drawing
        "sec.stroke_canvas": "Stroke & Canvas",
        "sec.autofade": "Auto-Fade",
        "sec.text_tool": "Text Tool",
        "sec.favorite_colors": "Favorite Colors",
        "set.line_weight": "Line Weight",
        "set.cursor_badge": "Show tool badge near cursor",
        "set.keep_drawings": "Keep drawings between sessions",
        "set.whiteboard_color": "Whiteboard Color",
        "set.quick_weight_mod": "Quick Line Weight Modifier (1–9)",
        "set.autofade_toggle": "Automatically erase strokes",
        "set.autofade_delay": "Delay",
        "set.note_hint": "Show placeholder when empty",
        "set.note_backdrop": "Show dark pill backdrop behind text",
        "set.note_font": "Font Family",
        "set.note_font_system": "System Default",
        "set.note_size": "Default Font Size",

        // Settings — Pointer
        "sec.preview": "Live Preview",
        "sec.highlight": "Highlight",
        "sec.spotlight": "Spotlight",
        "sec.zoom": "Zoom",
        "set.color": "Color",
        "set.shape": "Shape",
        "set.size": "Size",
        "set.opacity": "Opacity",
        "set.border": "Border",
        "set.border_color": "Border Color",
        "set.click_anim": "Click Animation",
        "set.glow": "Glow effect",
        "set.click_only": "Show only on click",
        "set.idle_hide": "Hide when inactive",
        "set.dim_opacity": "Dim Opacity",
        "set.lens_size": "Lens Size",
        "set.magnification": "Magnification",
        "set.fullscreen_zoom": "Full Screen Zoom",
        "set.dim_outside": "Dim background outside zoom",
        "set.test_click": "Preview Click",

        // Settings — Shortcuts
        "sec.global_shortcuts": "Global Shortcuts",
        "sec.board_shortcuts": "Drawing Overlay Shortcuts",
        "shortcuts.clear_global": "Clear Global",
        "shortcuts.clear_cursor": "Clear Cursor",
        "shortcuts.clear_board": "Clear Drawing",
        "shortcuts.reset_all": "Reset All to Default",
        "shortcuts.conflict_prefix": "Shortcut already used by ",
        "shortcuts.modifier_required": "Global shortcuts must include ⌘, ⌥, or ⌃.",

        // About & Updates
        "about.version_fmt": "Version %@ (Build %@)",
        "about.subtitle": "Open-source native macOS screen annotation & cursor effects toolkit.",
        "about.github": "GitHub Repository",
        "update.uptodate_title": "You're Up to Date",
        "update.uptodate_msg": "AirChalk %@ is currently the newest version available.",
        "update.available_title": "AirChalk %@ Available",
        "update.available_msg": "You have version %@. Would you like to download AirChalk %@ from GitHub Releases?",
        "update.download": "Download Release",
        "update.failed_title": "Update Check Failed",
        "update.error": "Unable to parse release metadata.",
        "update.ok": "OK",

        // Global Actions
        "act.g.toggleBoard": "Start / Stop Screen Drawing",
        "act.g.toggleBoardQuiet": "Start Drawing (Hide Controls)",
        "act.g.toggleHalo": "Toggle Cursor Highlight",
        "act.g.toggleBeam": "Toggle Cursor Spotlight",
        "act.g.toggleLoupe": "Toggle Cursor Zoom",
        "act.g.enlargePointerFX": "Increase Cursor Effect Size",
        "act.g.shrinkPointerFX": "Decrease Cursor Effect Size",
        "act.g.zoomIn": "Increase Zoom Level",
        "act.g.zoomOut": "Decrease Zoom Level",
        "act.g.toggleFullScreenZoom": "Toggle Full Screen Zoom",

        // Board Actions
        "act.b.toolFreehand": "Freehand",
        "act.b.toolArrow": "Arrow",
        "act.b.toolRectangle": "Rectangle",
        "act.b.toolCircle": "Circle",
        "act.b.toolStamp": "Numbered Stamp (①②③)",
        "act.b.toolNote": "Text",
        "act.b.swatch1": "Favorite Color 1",
        "act.b.swatch2": "Favorite Color 2",
        "act.b.swatch3": "Favorite Color 3",
        "act.b.swatch4": "Favorite Color 4",
        "act.b.swatch5": "Favorite Color 5",
        "act.b.toggleGradient": "Random Gradient",
        "act.b.toggleHighlighter": "Highlighter",
        "act.b.toggleWhiteboard": "Whiteboard / Blackboard / Glass",
        "act.b.toggleTouchDraw": "Touch Draw",
        "act.b.increaseStroke": "Increase Line Weight",
        "act.b.decreaseStroke": "Decrease Line Weight",
        "act.b.eraseAll": "Erase All / Selection",
        "act.b.undo": "Undo",
        "act.b.redo": "Redo",
        "act.b.copySelection": "Copy Selection",
        "act.b.pasteSelection": "Paste Annotations",
        "act.b.saveSnapshot": "Save Screenshot",
        "act.b.copySnapshot": "Copy Screenshot",
        "act.b.toggleControls": "Show / Hide Controls",
        "act.b.toggleCheatsheet": "Show / Hide Shortcuts"
    ]

    private static let zhTable: [String: String] = [
        "banner.weight_digit": "线宽：%d pt",
        "banner.weight": "线宽：%d pt",
        "banner.copied": "已复制 %d 项",
        "banner.interactive": "交互模式已开启，按住 %@ 在屏幕上绘制。",
        "banner.zoom_size": "放大镜尺寸：%d pt",
        "banner.spot_size": "聚光灯尺寸：%d pt",
        "banner.halo_size": "高亮尺寸：%d pt",
        "banner.zoom_level": "放大倍率：%.2fx",
        "banner.mute": "不再显示",
        "note.placeholder": "输入文字…",
        "rec.press": "请按下快捷键…",
        "rec.record": "录制",
        "snap.no_permission": "无法截取屏幕，请检查“录屏与系统录音”权限。",
        "snap.saved": "截图已保存：%@",
        "snap.failed": "截图保存失败。",
        "snap.copied": "截图已复制到剪贴板。",
        "snap.choose_title": "选择 AirChalk 截图保存目录",
        "tip.shift": "• 绘制时按住 ⇧：直线 / 正方形 / 正圆",
        "tip.option": "• 绘制矩形/圆时按住 ⌥：半透明填充",
        "tip.control": "• 绘制时按住 ⌃：临时反转自动渐隐",
        "tip.command": "• 按住 ⌘ 选择；松开后可按 Delete、方向键、⌘C/⌘V 或拖动操作选区",
        "tip.esc": "• Esc：结束文字输入 → 取消选区 → 退出标注",
        // Language
        "lang.system": "跟随系统",
        "lang.label": "界面语言",

        // Menus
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
        "menu.check_updates": "检查更新…",
        "menu.quit": "退出 AirChalk",
        "menu.window": "窗口",
        "menu.close": "关闭窗口",

        // Tabs & Windows
        "tab.general": "通用",
        "tab.drawing": "标注",
        "tab.pointer": "光标",
        "tab.shortcuts": "快捷键",
        "tab.about": "关于",
        "cheatsheet.title": "AirChalk 快捷键",
        "settings.title": "AirChalk 设置",
        "onboarding.title": "欢迎使用 AirChalk",
        "onboarding.cta": "开始使用",
        "onboarding.bullet1": "在任意应用或全屏演示文稿之上自由手绘、画箭头、图形、编号印章与文字批注。",
        "onboarding.bullet2": "开启光标高亮、全屏聚光灯与基于 ScreenCaptureKit 的实时放大镜。",
        "onboarding.bullet3": "随时通过顶部菜单栏图标或全局快捷键（⌃⌥A、⌃⌥H、⌃⌥S、⌃⌥Z）唤起。",

        // Tools
        "tool.freehand": "手绘画笔",
        "tool.arrow": "箭头",
        "tool.rectangle": "圆角矩形",
        "tool.circle": "圆形 / 椭圆",
        "tool.stamp": "编号印章",
        "tool.note": "文字批注",

        // Floating Palette
        "palette.drag": "拖拽移动工具条",
        "palette.swatch": "收藏色 %d",
        "palette.gradient": "随机渐变画笔",
        "palette.weight": "循环切换预设线宽",
        "palette.highlighter": "荧光笔",
        "palette.backdrop": "切换白板 / 黑板 / 毛玻璃",
        "palette.undo": "撤销",
        "palette.redo": "重做",
        "palette.snapshot": "保存截图",
        "palette.erase": "擦除选区 / 清屏",
        "palette.stop": "退出屏幕标注 (Esc)",

        // Banners
        "banner.highlighter_on": "荧光笔已开启",
        "banner.highlighter_off": "荧光笔已关闭",
        "banner.touch_on": "触控绘图已开启",
        "banner.touch_off": "触控绘图已关闭",
        "banner.backdrop_off": "透明画布模式",
        "banner.backdrop_whiteboard": "白板模式",
        "banner.backdrop_blackboard": "黑板模式",
        "banner.backdrop_frosted": "毛玻璃遮罩模式",
        "banner.fullscreen_zoom_on": "已切换为全屏缩放",
        "banner.fullscreen_zoom_off": "已切换为窗口缩放",

        // Enum Labels
        "geometry.circle": "圆形",
        "geometry.squircle": "圆角方形",
        "geometry.diamond": "菱形",
        "ring.none": "无边框",
        "ring.solid": "实线边框",
        "ring.dashed": "虚线边框",
        "click.none": "无动画",
        "click.scale": "点击缩放",
        "click.spin": "点击旋转",

        // Settings — General
        "sec.app": "应用",
        "sec.interaction": "交互穿透模式",
        "sec.screenshots": "屏幕截图",
        "sec.reset": "重置",
        "set.launch_login": "开机自动启动 AirChalk",
        "set.show_menubar": "显示顶部菜单栏图标",
        "set.show_dock": "显示程序坞（Dock）图标",
        "set.halo_login": "启动时自动开启光标高亮",
        "set.passthrough_first": "批注时默认穿透操作底层应用",
        "set.passthrough_key": "切换触发键",
        "set.passthrough_hint": "按住触发键即可在“屏幕绘图”与“穿透点击底层应用”之间临时切换。",
        "set.save_folder": "截图保存目录",
        "set.choose_folder": "选择目录…",
        "set.capture_sound": "截图时播放相机快门音效",
        "set.reset_all": "重置全部设置…",
        "set.reset_confirm": "确认重置全部设置？",
        "set.reset_msg": "所有偏好设置与自定义快捷键将恢复为出厂默认值。",
        "set.cancel": "取消",
        "set.confirm_reset": "确认重置",

        // Settings — Drawing
        "sec.stroke_canvas": "画笔与画布",
        "sec.autofade": "自动渐隐擦除",
        "sec.text_tool": "文字批注",
        "sec.favorite_colors": "5 个收藏色",
        "set.line_weight": "默认线宽",
        "set.cursor_badge": "在光标旁显示工具徽章",
        "set.keep_drawings": "退出标注后保留上次画作",
        "set.whiteboard_color": "白板背景色",
        "set.quick_weight_mod": "数字键 1–9 直达线宽修饰键",
        "set.autofade_toggle": "自动渐隐清除笔迹与文字",
        "set.autofade_delay": "停留时长",
        "set.note_hint": "空文本框显示提示占位符",
        "set.note_backdrop": "文字后方显示半透明深色底框",
        "set.note_font": "批注字体",
        "set.note_font_system": "系统默认字体",
        "set.note_size": "默认字号",

        // Settings — Pointer
        "sec.preview": "实时样式预览",
        "sec.highlight": "光标高亮",
        "sec.spotlight": "聚光灯",
        "sec.zoom": "放大镜",
        "set.color": "颜色",
        "set.shape": "形状",
        "set.size": "尺寸",
        "set.opacity": "不透明度",
        "set.border": "边框样式",
        "set.border_color": "边框颜色",
        "set.click_anim": "点击动效",
        "set.glow": "发光效果",
        "set.click_only": "仅在鼠标点击时显示",
        "set.idle_hide": "静置时自动隐藏",
        "set.dim_opacity": "暗幕遮罩浓度",
        "set.lens_size": "镜框尺寸",
        "set.magnification": "放大倍率",
        "set.fullscreen_zoom": "全屏缩放模式",
        "set.dim_outside": "暗化放大镜外部区域",
        "set.test_click": "模拟点击",

        // Settings — Shortcuts
        "sec.global_shortcuts": "全局快捷键",
        "sec.board_shortcuts": "批注模式快捷键",
        "shortcuts.clear_global": "清空全局",
        "shortcuts.clear_cursor": "清空光标",
        "shortcuts.clear_board": "清空标注",
        "shortcuts.reset_all": "恢复默认快捷键",
        "shortcuts.conflict_prefix": "该快捷键已被占用：",
        "shortcuts.modifier_required": "全局快捷键必须包含 ⌘、⌥ 或 ⌃ 修饰键。",

        // About & Updates
        "about.version_fmt": "版本 %@（构建 %@）",
        "about.subtitle": "开源原生 macOS 屏幕批注与光标特效工具箱。",
        "about.github": "GitHub 开源仓库",
        "update.uptodate_title": "已是最新版本",
        "update.uptodate_msg": "当前安装的 AirChalk %@ 已是最新版本。",
        "update.available_title": "发现新版本 AirChalk %@",
        "update.available_msg": "当前版本为 %@，是否前往 GitHub Releases 下载最新版的 AirChalk %@？",
        "update.download": "前往下载",
        "update.failed_title": "检查更新失败",
        "update.error": "无法解析版本发布信息。",
        "update.ok": "好",

        // Global Actions
        "act.g.toggleBoard": "开始 / 停止屏幕标注",
        "act.g.toggleBoardQuiet": "静默标注（隐藏工具条）",
        "act.g.toggleHalo": "开关光标高亮",
        "act.g.toggleBeam": "开关聚光灯",
        "act.g.toggleLoupe": "开关光标放大镜",
        "act.g.enlargePointerFX": "放大光标特效尺寸",
        "act.g.shrinkPointerFX": "缩小光标特效尺寸",
        "act.g.zoomIn": "增大放大镜倍率",
        "act.g.zoomOut": "减小放大镜倍率",
        "act.g.toggleFullScreenZoom": "切换全屏缩放",

        // Board Actions
        "act.b.toolFreehand": "手绘画笔",
        "act.b.toolArrow": "箭头",
        "act.b.toolRectangle": "圆角矩形",
        "act.b.toolCircle": "圆形 / 椭圆",
        "act.b.toolStamp": "编号印章 (①②③)",
        "act.b.toolNote": "文字批注",
        "act.b.swatch1": "收藏色 1",
        "act.b.swatch2": "收藏色 2",
        "act.b.swatch3": "收藏色 3",
        "act.b.swatch4": "收藏色 4",
        "act.b.swatch5": "收藏色 5",
        "act.b.toggleGradient": "随机渐变画笔",
        "act.b.toggleHighlighter": "荧光笔",
        "act.b.toggleWhiteboard": "白板 / 黑板 / 毛玻璃",
        "act.b.toggleTouchDraw": "触控绘图",
        "act.b.increaseStroke": "加粗线宽",
        "act.b.decreaseStroke": "减细线宽",
        "act.b.eraseAll": "擦除选区 / 清屏",
        "act.b.undo": "撤销",
        "act.b.redo": "重做",
        "act.b.copySelection": "复制选区",
        "act.b.pasteSelection": "粘贴批注",
        "act.b.saveSnapshot": "保存截图",
        "act.b.copySnapshot": "复制截图",
        "act.b.toggleControls": "显隐悬浮工具条",
        "act.b.toggleCheatsheet": "显隐快捷键速查"
    ]
}
