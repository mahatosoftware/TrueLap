import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "in.mahato.truelap/video_overlay",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "burnTimestampOverlay",
              let args = call.arguments as? [String: Any] else {
          result(FlutterMethodNotImplemented)
          return
        }
        let params = VideoOverlayProcessor.Params(
          inputPath: args["inputPath"] as? String ?? "",
          outputPath: args["outputPath"] as? String ?? "",
          burnTimestamp: args["burnTimestamp"] as? Bool ?? true,
          burnFinishLine: args["burnFinishLine"] as? Bool ?? true,
          finishLineX: CGFloat((args["finishLineX"] as? NSNumber)?.doubleValue ?? 0.52),
          position: args["position"] as? String ?? "topLeft",
          formatPreset: args["formatPreset"] as? String ?? "fullWithMillis",
          fontSize: CGFloat((args["fontSize"] as? NSNumber)?.doubleValue ?? 14.0),
          textColorArgb: (args["textColorArgb"] as? NSNumber)?.intValue ?? -1,
          backgroundOpacity: CGFloat((args["backgroundOpacity"] as? NSNumber)?.doubleValue ?? 0.72),
          tournamentName: args["tournamentName"] as? String ?? "SportsTurf Meet",
          matchId: args["matchId"] as? String ?? "MATCH-01",
          cameraLabel: args["cameraLabel"] as? String ?? "Finish Line Cam A",
          recordingStartEpochMillis: (args["recordingStartEpochMillis"] as? NSNumber)?.int64Value ?? 0,
          utcOffsetMillis: (args["utcOffsetMillis"] as? NSNumber)?.intValue ?? 0,
          matchElapsedAtStartMillis: (args["matchElapsedAtStartMillis"] as? NSNumber)?.int64Value ?? 0
        )
        DispatchQueue.global(qos: .userInitiated).async {
          let response = VideoOverlayProcessor.process(params: params)
          DispatchQueue.main.async {
            result(response)
          }
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
