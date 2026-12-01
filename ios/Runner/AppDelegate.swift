import Flutter
import UIKit
import UserNotifications
import background_fetch
import WidgetKit

/// Tên App Group thật sau khi ký: SideStore/AltStore đổi tên group (vd. group.com.tramkien.hau.<TEAMID>).
/// Đọc từ embedded.mobileprovision; không có (bản App Store) thì dùng group gốc.
/// Giữ giống hệt bản trong ScheduleWidgetKit.swift của widget.
enum TramKienAppGroup {
  static let fallback = "group.vn.edu.hau.tramkien"
  static let id: String = {
    let url = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
    guard let data = try? Data(contentsOf: url),
          let start = data.range(of: Data("<?xml".utf8)),
          let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
          let plist = try? PropertyListSerialization.propertyList(
            from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil) as? [String: Any],
          let entitlements = plist["Entitlements"] as? [String: Any],
          let groups = entitlements["com.apple.security.application-groups"] as? [String]
    else { return fallback }
    return groups.first(where: {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    }) ?? fallback
  }()
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    
    // GeneratedPluginRegistrant sẽ tự động đăng ký các plugin bao gồm BackgroundFetch
    
    if let controller = window?.rootViewController as? FlutterViewController {
      let widgetChannel = FlutterMethodChannel(name: "com.tramkien.hau/widget", binaryMessenger: controller.binaryMessenger)
      widgetChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
        switch call.method {
        case "updateWidget":
          if #available(iOS 14.0, *) {
            if let sharedDefaults = UserDefaults(suiteName: TramKienAppGroup.id) {
              let standardDefaults = UserDefaults.standard
              let keys = [
                "flutter.widget_schedule_snapshot",
                "widget_schedule_snapshot",
                "flutter.widget_schedule_data",
                "flutter.widget_schedule_data_single_day",
                "flutter.widget_schedule_data_three_days",
                "flutter.widget_schedule_data_seven_days",
                "flutter.widget_schedule_data_tomorrow",
                "flutter.widget_theme_config"
              ]
              for key in keys {
                if let val = standardDefaults.object(forKey: key) {
                  sharedDefaults.set(val, forKey: key)
                  let strippedKey = key.replacingOccurrences(of: "flutter.", with: "")
                  sharedDefaults.set(val, forKey: strippedKey)
                }
              }
            }
            WidgetCenter.shared.reloadAllTimelines()
            result(true)
          } else {
            result(false)
          }
        case "getAppGroupId":
          result(TramKienAppGroup.id)
        case "getAppGroupDebugInfo":
          // [TEST-APPGROUP] Chẩn đoán App Group sau khi ký lại bằng Sideloadly — gỡ sau khi test xong
          result(AppDelegate.appGroupDebugInfo())
        case "getAppGroupDirectory":
          if let containerUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TramKienAppGroup.id) {
            result(containerUrl.path)
          } else {
            result(nil)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      let intentChannel = FlutterMethodChannel(name: "com.tramkien.hau/initial_intent", binaryMessenger: controller.binaryMessenger)
      intentChannel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
        switch call.method {
        case "getInitialRoute":
          result(self?.initialUrlString)
        case "clearInitialIntent":
          self?.initialUrlString = nil
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private var initialUrlString: String? = nil

  // [TEST-APPGROUP] Đọc entitlements từ embedded.mobileprovision của app và widget — gỡ sau khi test xong
  private static func readProvisionEntitlements(_ url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url),
          let start = data.range(of: Data("<?xml".utf8)),
          let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
          let plist = try? PropertyListSerialization.propertyList(
            from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil) as? [String: Any]
    else { return nil }
    return plist["Entitlements"] as? [String: Any]
  }

  private static func appGroupDebugInfo() -> String {
    let fixedGroup = "group.vn.edu.hau.tramkien"
    var lines: [String] = []
    lines.append("App bundle: \(Bundle.main.bundleIdentifier ?? "?")")

    let appProv = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
    let appEnt = readProvisionEntitlements(appProv)
    let appGroups = appEnt?["com.apple.security.application-groups"] as? [String] ?? []
    lines.append("App provision: \(appEnt == nil ? "KHÔNG đọc được" : "OK")")
    lines.append("App groups: \(appGroups.isEmpty ? "(trống)" : appGroups.joined(separator: ", "))")

    var widgetGroups: [String] = []
    if let plugins = Bundle.main.builtInPlugInsURL,
       let items = try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil) {
      if items.isEmpty { lines.append("Widget: KHÔNG có appex trong PlugIns") }
      for appex in items where appex.pathExtension == "appex" {
        let ent = readProvisionEntitlements(appex.appendingPathComponent("embedded.mobileprovision"))
        let groups = ent?["com.apple.security.application-groups"] as? [String] ?? []
        widgetGroups.append(contentsOf: groups)
        lines.append("Widget \(appex.lastPathComponent)")
        lines.append("  bundle: \(Bundle(url: appex)?.bundleIdentifier ?? "?")")
        lines.append("  provision: \(ent == nil ? "KHÔNG đọc được" : "OK")")
        lines.append("  groups: \(groups.isEmpty ? "(trống)" : groups.joined(separator: ", "))")
      }
    } else {
      lines.append("Widget: KHÔNG có thư mục PlugIns")
    }

    let fixedOk = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: fixedGroup) != nil
    lines.append("Container '\(fixedGroup)': \(fixedOk ? "truy cập ĐƯỢC" : "KHÔNG truy cập được")")
    let hasSnapshot = UserDefaults(suiteName: fixedGroup)?.string(forKey: "widget_schedule_snapshot") != nil
    lines.append("Snapshot trong group cố định: \(hasSnapshot ? "CÓ" : "KHÔNG")")

    for g in Set(appGroups + widgetGroups) where g != fixedGroup {
      let ok = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil
      lines.append("Container '\(g)': \(ok ? "truy cập ĐƯỢC" : "KHÔNG truy cập được")")
    }
    let shared = Set(appGroups).intersection(widgetGroups)
    lines.append("Group chung app+widget: \(shared.isEmpty ? "KHÔNG CÓ" : shared.joined(separator: ", "))")
    lines.append("Group app đang dùng: \(TramKienAppGroup.id)")
    let hasResolvedSnapshot = UserDefaults(suiteName: TramKienAppGroup.id)?.string(forKey: "widget_schedule_snapshot") != nil
    lines.append("Snapshot trong group đang dùng: \(hasResolvedSnapshot ? "CÓ" : "KHÔNG")")
    return lines.joined(separator: "\n")
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey : Any] = [:]
  ) -> Bool {
    let urlStr = url.absoluteString
    if urlStr.starts(with: "tramkien://") {
      initialUrlString = urlStr
      if let controller = window?.rootViewController as? FlutterViewController {
        let channel = FlutterMethodChannel(name: "com.tramkien.hau/initial_intent", binaryMessenger: controller.binaryMessenger)
        channel.invokeMethod("onNewIntent", arguments: urlStr)
      }
      return true
    }
    return super.application(app, open: url, options: options)
  }

  // Hiển thị thông báo kể cả khi app đang mở (foreground)
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .badge, .sound])
  }
}
