import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "lifetime/storage",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "availableBytes" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard
          let args = call.arguments as? [String: Any],
          let path = args["path"] as? String,
          !path.isEmpty
        else {
          result(FlutterError(code: "invalid_args", message: "path is required", details: nil))
          return
        }
        do {
          var url = URL(fileURLWithPath: path)
          let fm = FileManager.default
          while !fm.fileExists(atPath: url.path) {
            let parent = url.deletingLastPathComponent()
            if parent.path == url.path { break }
            url = parent
          }
          let values = try url.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
          ])
          if let important = values.volumeAvailableCapacityForImportantUsage {
            result(NSNumber(value: important))
          } else if let free = values.volumeAvailableCapacity {
            result(NSNumber(value: free))
          } else {
            result(FlutterError(
              code: "availableBytes_failed",
              message: "No se pudo comprobar el espacio libre.",
              details: nil
            ))
          }
        } catch {
          result(FlutterError(
            code: "availableBytes_failed",
            message: error.localizedDescription,
            details: nil
          ))
        }
      }
    }
    return launched
  }
}
