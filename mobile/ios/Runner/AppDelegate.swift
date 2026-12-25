import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var sirenPlayer: AVAudioPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DemoSirenPlugin")
    guard let messenger = registrar?.messenger() else { return }
    let channel = FlutterMethodChannel(name: "com.smarttourguide/demo_siren", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "startSiren":
        result(self?.startDemoSiren() ?? false)
      case "stopSiren":
        self?.stopDemoSiren()
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func startDemoSiren() -> Bool {
    stopDemoSiren()
    let assetKey = FlutterDartProject.lookupKey(forAsset: "assets/audio/demo_siren.wav")
    guard let path = Bundle.main.path(forResource: assetKey, ofType: nil) else {
      return false
    }
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
      try AVAudioSession.sharedInstance().setActive(true)
      let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      player.numberOfLoops = -1
      player.prepareToPlay()
      player.play()
      sirenPlayer = player
      return true
    } catch {
      return false
    }
  }

  private func stopDemoSiren() {
    sirenPlayer?.stop()
    sirenPlayer = nil
  }
}

