import Flutter
import UIKit
import AuthenticationServices

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioSessionBridge: AudioSessionBridge?
  private var documentExportBridge: DocumentExportBridge?
  private var storagePolicyBridge: StoragePolicyBridge?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SobranoAppleSignIn") {
      registrar.register(AppleButtonFactory(messenger: registrar.messenger()), withId: "sobrano/apple")
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DictAIAudioSession") {
      audioSessionBridge = AudioSessionBridge(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DictAIStoragePolicy") {
      storagePolicyBridge = StoragePolicyBridge(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DictAIDocumentExport") {
      documentExportBridge = DocumentExportBridge(messenger: registrar.messenger())
    }
  }
}

private final class AppleButtonFactory: NSObject, FlutterPlatformViewFactory {
  let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    AppleButton(frame: frame, id: viewId, messenger: messenger)
  }
}

private final class AppleButton: NSObject, FlutterPlatformView, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
  private let button = ASAuthorizationAppleIDButton(type: .continue, style: .black)
  private let channel: FlutterMethodChannel
  private var controller: ASAuthorizationController?
  private var anchor: UIWindow?
  private var nonce = ""
  private var challenge = ""
  private var preparing = false

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "sobrano/apple/\(id)", binaryMessenger: messenger)
    super.init()
    button.frame = frame
    button.cornerRadius = 28
    button.addTarget(self, action: #selector(start), for: .touchUpInside)
  }

  func view() -> UIView { button }

  @objc private func start() {
    guard !preparing, controller == nil, button.window != nil else { return }
    preparing = true
    button.isEnabled = false
    channel.invokeMethod("prepare", arguments: nil) { [weak self] result in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.preparing = false
        guard let data = result as? [String: String],
              let nonce = data["nonce"], let challenge = data["challenge"],
              let window = self.button.window else {
          self.button.isEnabled = true
          self.channel.invokeMethod("cancelled", arguments: nil)
          return
        }
        self.anchor = window
        self.nonce = nonce
        self.challenge = challenge
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email, .fullName]
        request.nonce = nonce
        let flow = ASAuthorizationController(authorizationRequests: [request])
        self.controller = flow
        flow.delegate = self
        flow.presentationContextProvider = self
        flow.performRequests()
      }
    }
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    anchor ?? ASPresentationAnchor()
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
    defer { self.controller = nil; anchor = nil; button.isEnabled = true; nonce = ""; challenge = "" }
    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
          let data = credential.authorizationCode, let code = String(data: data, encoding: .utf8),
          let tokenData = credential.identityToken, let identity = String(data: tokenData, encoding: .utf8) else {
      channel.invokeMethod("failed", arguments: nil)
      return
    }
    let display = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) } ?? ""
    channel.invokeMethod("authorized", arguments: ["code": code, "identity_token": identity, "nonce": nonce, "challenge": challenge, "display_name": display])
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    self.controller = nil
    anchor = nil
    button.isEnabled = true
    nonce = ""
    challenge = ""
    channel.invokeMethod((error as? ASAuthorizationError)?.code == .canceled ? "cancelled" : "failed", arguments: nil)
  }
}
