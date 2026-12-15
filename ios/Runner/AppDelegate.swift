import Flutter
import Photos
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
      name: "com.example.mobileapp/tongue_export",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "savePng" || call.method == "sharePng" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let png = call.arguments as? FlutterStandardTypedData, !png.data.isEmpty else {
        result(FlutterError(code: "invalid", message: "Missing PNG", details: nil))
        return
      }
      if call.method == "sharePng" {
        DispatchQueue.main.async {
          let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
          guard var presenter = window?.rootViewController,
                let image = UIImage(data: png.data) else {
            result(FlutterError(code: "share", message: "Cannot present image", details: nil))
            return
          }
          while let top = presenter.presentedViewController { presenter = top }
          let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
          if let popover = sheet.popoverPresentationController {
            let bounds = presenter.view.bounds
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: bounds.maxX - 28, y: presenter.view.safeAreaInsets.top + 28, width: 1, height: 1)
          }
          sheet.completionWithItemsHandler = { _, completed, _, error in
            if error != nil {
              result(FlutterError(code: "share", message: "Cannot share image", details: nil))
            } else {
              result(completed ? "shared" : "cancelled")
            }
          }
          presenter.present(sheet, animated: true)
        }
        return
      }
      func save() {
        PHPhotoLibrary.shared().performChanges({
          PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png.data, options: nil)
        }) { success, _ in
          DispatchQueue.main.async {
            if success {
              result("photos")
            } else {
              result(FlutterError(code: "save", message: "Could not save image", details: nil))
            }
          }
        }
      }
      if #available(iOS 14, *) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
          DispatchQueue.main.async {
            if status == .authorized || status == .limited {
              save()
            } else {
              result(FlutterError(code: "denied", message: "Photos access denied", details: nil))
            }
          }
        }
      } else {
        save()
      }
    }
  }
}
