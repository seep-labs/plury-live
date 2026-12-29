import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    keepModelsOutOfBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// The models are large and can be downloaded again, so they do not belong in the phone's backup. The mark on the folder
  /// covers what is in it. lib/main.dart uses the same folder.
  private func keepModelsOutOfBackup() {
    do {
      let support = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      var models = support.appendingPathComponent("models", isDirectory: true)
      try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try models.setResourceValues(values)
    } catch {
      NSLog("The models stay in the backup: %@", error.localizedDescription)
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
