import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.anvieo/device_info",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getPowerInfo":
        result(Self.powerInfo())
      case "getBatteryLevel":
        result(Self.powerInfo()["battery_level"])
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func powerInfo() -> [String: Any] {
    let device = UIDevice.current
    let wasMonitoring = device.isBatteryMonitoringEnabled
    device.isBatteryMonitoringEnabled = true
    defer { device.isBatteryMonitoringEnabled = wasMonitoring }

    var info: [String: Any] = [
      "power_save_mode": ProcessInfo.processInfo.isLowPowerModeEnabled
    ]
    if device.batteryLevel >= 0 {
      info["battery_level"] = Int((device.batteryLevel * 100).rounded())
    }
    switch device.batteryState {
    case .charging: info["battery_state"] = "charging"
    case .full: info["battery_state"] = "full"
    case .unplugged: info["battery_state"] = "discharging"
    default: break
    }
    return info
  }
}
