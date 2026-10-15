import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // SPEC 24: Para iOS, permite mostrar notificaciones cuando la app está en primer plano
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // SPEC 24: sin este delegate el sistema no avisa al plugin, así que en iOS
    // la notificación no aparece con la app en primer plano y el toque no se
    // captura (requisito del README de flutter_local_notifications 17.2.3).
    // `super` de FlutterAppDelegate ya conforma UNUserNotificationCenterDelegate,
    // por eso el cast no puede fallar acá.
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
