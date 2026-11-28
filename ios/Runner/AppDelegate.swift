import Flutter
import UIKit
import Foundation
import FirebaseMessaging
import GoogleMobileAds
import google_mobile_ads
import UserNotifications
import CallKit
import AVFAudio
import PushKit
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKPushRegistryDelegate, CallkitIncomingAppDelegate {
  private let shareDefaults = UserDefaults(suiteName: "group.com.griotcowrie.griot_cowrie")
  private var shareEventSink: FlutterEventSink?
  private var voipRegistry: PKPushRegistry?
  private var voipPushToken: String?
  private var voipChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    // Firebase Messaging normally performs this through swizzling, but an
    // explicit registration keeps APNs token delivery reliable when other
    // notification/call plugins are also installed in the app.
    application.registerForRemoteNotifications()
    let registry = PKPushRegistry(queue: .main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    voipRegistry = registry
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Keep the APNs token handoff explicit. Firebase normally installs this
  // callback through method swizzling, but Flutter plugins that also handle
  // remote/VoIP notifications can prevent the swizzled callback from being
  // reached. Without this assignment FCM can return no usable iOS token and
  // the device is never registered with the backend.
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Foundation.Data
  ) {
    Messaging.messaging().apnsToken = deviceToken
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    NSLog("Griot push registration failed: %@", error.localizedDescription)
  }

  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    guard type == .voIP else { return }
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    voipPushToken = token
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token)
    voipChannel?.invokeMethod("voipTokenUpdated", arguments: token)
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    guard type == .voIP else { return }
    voipPushToken = nil
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
    voipChannel?.invokeMethod("voipTokenUpdated", arguments: "")
  }

  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    guard type == .voIP else { completion(); return }
    let body = payload.dictionaryPayload
    let id = body["id"] as? String ?? UUID().uuidString
    // CallKit's incoming banner is intentionally compact. A long profile
    // name can otherwise be clipped into the header on iPhone; the complete
    // payload is still retained in `extra` for the in-app call screen.
    let caller = compactCallLabel(
      (body["callerName"] as? String)
        ?? (body["nameCaller"] as? String)
        ?? (body["caller_name"] as? String)
        ?? "Griot contact"
    )
    let handle = compactCallLabel(
      (body["callerHandle"] as? String)
        ?? (body["handle"] as? String)
        ?? (body["caller_handle"] as? String)
        ?? caller
    )
    let isVideo = body["isVideo"] as? Bool ?? false
    let callData = flutter_callkit_incoming.Data(
      id: id,
      nameCaller: caller,
      handle: handle,
      type: isVideo ? 1 : 0
    )
    let extra = body.reduce(into: [String: Any]()) { result, item in
      result[String(describing: item.key)] = item.value
    }
    callData.extra = extra as NSDictionary
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.showCallkitIncoming(
      callData,
      fromPushKit: true,
      completion: completion
    )
  }

  func onAccept(_ call: Call, _ action: CXAnswerCallAction) {
    action.fulfill()
  }

  func onDecline(_ call: Call, _ action: CXEndCallAction) {
    action.fulfill()
  }

  func onEnd(_ call: Call, _ action: CXEndCallAction) {
    action.fulfill()
  }

  func onTimeOut(_ call: Call) {}
  func didActivateAudioSession(_ audioSession: AVAudioSession) {}
  func didDeactivateAudioSession(_ audioSession: AVAudioSession) {}
  func providerDidReset() {}

  private func compactCallLabel(_ value: String) -> String {
    let normalized = value
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard normalized.count > 32 else { return normalized }
    return String(normalized.prefix(29)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let voipChannel = FlutterMethodChannel(name: "griot/native_calls", binaryMessenger: messenger)
    self.voipChannel = voipChannel
    voipChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getVoipToken" else { result(FlutterMethodNotImplemented); return }
      result([
        "token": self?.voipPushToken ?? "",
        "deviceId": UIDevice.current.identifierForVendor?.uuidString ?? ""
      ])
    }
    let methodChannel = FlutterMethodChannel(name: "griot/share_receiver", binaryMessenger: messenger)
    methodChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getInitialShare" else { result(FlutterMethodNotImplemented); return }
      result(self?.consumePendingShare())
    }

    // ReplayKit runs in the embedded broadcast extension process. ZEGO's
    // normal stop call can stop the main-engine source while the extension
    // remains alive, leaving iOS showing “Broadcasting” after a call ends.
    // Expose an explicit Darwin notification bridge so Flutter cleanup can
    // always terminate that extension as well.
    let screenShareChannel = FlutterMethodChannel(name: "griot/screen_share", binaryMessenger: messenger)
    screenShareChannel.setMethodCallHandler { call, result in
      guard call.method == "stopReplayKitBroadcast" else {
        result(FlutterMethodNotImplemented)
        return
      }
      CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFNotificationName("ZGFinishReplayKitBroadcastNotificationName" as CFString),
        nil,
        nil,
        true
      )
      result(nil)
    }
    let notificationChannel = FlutterMethodChannel(name: "griot/notifications", binaryMessenger: messenger)
    notificationChannel.setMethodCallHandler { call, result in
      guard call.method == "clearDeliveredNotifications" else {
        result(FlutterMethodNotImplemented)
        return
      }
      UNUserNotificationCenter.current().removeAllDeliveredNotifications()
      UIApplication.shared.applicationIconBadgeNumber = 0
      result(nil)
    }
    let eventChannel = FlutterEventChannel(name: "griot/share_receiver/events", binaryMessenger: messenger)
    eventChannel.setStreamHandler(self)

    // Register the NativeAdFactory with the implicit engine's plugin registry
    let factory = GriotNativeAdFactory()
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(engineBridge.pluginRegistry, factoryId: "griot_native_ad", nativeAdFactory: factory)
  }

  override func application(_ app: UIApplication, open url: URL,
                             options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
    if url.scheme == "griot", url.host == "share", let shareEventSink {
      if let payload = consumePendingShare() { shareEventSink(payload) }
      return true
    }
    return super.application(app, open: url, options: options)
  }

  private func consumePendingShare() -> [String: Any]? {
    guard let payload = shareDefaults?.dictionary(forKey: "pending_shared_content") else { return nil }
    shareDefaults?.removeObject(forKey: "pending_shared_content")
    return payload
  }
}

extension AppDelegate: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    shareEventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    shareEventSink = nil
    return nil
  }
}
