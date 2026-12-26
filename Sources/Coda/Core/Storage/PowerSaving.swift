import Foundation

/// 省电与温控：全局省电开关，加上系统低电量模式与设备温度状态。
/// 开关本身存在 `SettingsManager.powerSavingEnabled`；这里给非视图代码
/// 一个同步读取入口，键名必须与 `SettingsManager.Keys.powerSaving` 一致。
enum PowerSaving {
    static let defaultsKey = "settings.powerSaving"

    /// 用户手动开启的全局省电。
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: defaultsKey)
    }

    /// 设备当前温度状态。
    static var thermalState: ProcessInfo.ThermalState {
        ProcessInfo.processInfo.thermalState
    }

    /// 系统低电量模式是否开启。
    static var isLowPowerMode: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// 是否应降低后台与渲染开销：手动省电、低电量模式，或设备明显发热
    /// （serious / critical）时为真。流体背景、封面流动动画、队列预取与
    /// 流光呼吸浮动都读它。
    static var shouldReduceWork: Bool {
        isEnabled || isLowPowerMode
            || thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    /// 温度状态的中文描述，给省电与温控页显示。
    static var thermalDescription: String {
        switch thermalState {
        case .nominal: return String(localized: "正常")
        case .fair: return String(localized: "微热")
        case .serious: return String(localized: "较热")
        case .critical: return String(localized: "过热")
        @unknown default: return String(localized: "未知")
        }
    }

    /// 一行状态摘要，如「全局省电已开 · 温度正常」。
    static var statusSummary: String {
        var parts: [String] = []
        if isEnabled { parts.append(String(localized: "全局省电已开")) }
        if isLowPowerMode { parts.append(String(localized: "低电量模式")) }
        parts.append(String(localized: "温度\(thermalDescription)"))
        return parts.joined(separator: " · ")
    }
}
