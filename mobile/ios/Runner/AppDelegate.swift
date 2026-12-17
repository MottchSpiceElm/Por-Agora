import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, UIDocumentPickerDelegate {
  private var pending: FlutterResult?
  private let archive = FileManager.default.temporaryDirectory.appendingPathComponent("por-agora.zip")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    try? FileManager.default.removeItem(at: archive)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "br.com.por_agora/export",
                                         binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { [weak self, weak controller] call, reply in
        guard let self = self, let controller = controller, self.pending == nil else {
          reply(FlutterError(code: "unavailable", message: nil, details: nil))
          return
        }
        switch call.method {
        case "prepare":
          reply(self.archive.path)
        case "save":
          self.pending = reply
          let picker = UIDocumentPickerViewController(url: self.archive, in: .exportToService)
          picker.delegate = self
          controller.present(picker, animated: !UIAccessibility.isReduceMotionEnabled)
        default:
          reply(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pending?(false)
    pending = nil
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    pending?(!urls.isEmpty)
    pending = nil
  }
}
