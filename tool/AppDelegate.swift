import AVFoundation
import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    // Set this early, or a tap on a reminder that starts Ark is lost.
    UNUserNotificationCenter.current().delegate = Ark.shared
    Ark.keepOutOfBackups()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "Ark") { Ark.register(with: r) }
  }
}

/// Takes in files that are opened with Ark, and saves or shares files as Luca says: the iPhone's side of
/// lib/native.dart, as MainActivity.kt is Android's.
class Ark: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  static let shared = Ark()
  private var line: FlutterMethodChannel?
  private var incoming: [URL] = []
  private var picking: FlutterResult?
  private var saving: FlutterResult?
  private var taking: FlutterResult?
  private var reminded = false
  private var listening = false
  private var hides = false
  private var cover: UIView?

  static func register(with registrar: FlutterPluginRegistrar) {
    let line = FlutterMethodChannel(name: "ark", binaryMessenger: registrar.messenger())
    shared.line = line
    registrar.addMethodCallDelegate(shared, channel: line)
    registrar.addSceneDelegate(shared)
    try? FileManager.default.removeItem(at: out)
  }

  /// The vault stays on this device, as on Android: iCloud and a computer's backup leave it out.
  static func keepOutOfBackups() {
    guard var at = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
    try? FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
    var not = URLResourceValues()
    not.isExcludedFromBackup = true
    try? at.setResourceValues(not)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let with = call.arguments as? [String: Any]
    let name = with?["name"] as? String ?? "File"
    let bytes = (with?["bytes"] as? FlutterStandardTypedData)?.data
    switch call.method {
    case "take": incoming.isEmpty ? result(nil) : read(incoming.removeFirst(), result)
    case "pick": pick(call.arguments as? String, result)
    case "photo": photo(call.arguments as? Bool == true, result)
    case "print": print(name, bytes ?? Data(), result)
    case "share": share(name, bytes ?? Data(), result)
    case "save": save(name, bytes, with?["path"] as? String, result)
    case "private":
      hides = call.arguments as? Bool == true
      result(nil)
    case "rate":
      let best = Double(UIScreen.main.maximumFramesPerSecond), saver = ProcessInfo.processInfo.isLowPowerModeEnabled
      result(["now": saver ? min(60, best) : best, "best": best, "saver": saver])
    case "awake":
      UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool == true
      result(nil)
    case "zone": result(TimeZone.current.identifier)
    case "may notify": mayNotify(result)
    case "remind": remind(call.arguments as? [[String: Any]] ?? [], result)
    case "was reminded":
      listening = true
      result(reminded)
      reminded = false
    default: result(FlutterMethodNotImplemented)
    }
  }

  // Files that come in

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions?) -> Bool {
    cameIn(options?.urlContexts ?? [])
  }

  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) -> Bool { cameIn(contexts) }

  private func cameIn(_ all: Set<UIOpenURLContext>) -> Bool {
    let files = all.map { $0.url }.filter { $0.isFileURL }
    if files.isEmpty { return false }
    incoming += files
    line?.invokeMethod("incoming", arguments: nil)
    return true
  }

  /// A file's own name and what's in it. iOS makes a copy for Ark on the way: it's deleted once it's read.
  private func read(_ file: URL, _ result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let scoped = file.startAccessingSecurityScopedResource()
      defer {
        if scoped { file.stopAccessingSecurityScopedResource() }
        if Ark.isOurs(file) { try? FileManager.default.removeItem(at: file) }
      }
      let answer: Any
      if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 200_000_000 {
        answer = FlutterError(code: "big", message: "That file is over 200 MB, which is too big for now.", details: nil)
      } else if let data = try? Data(contentsOf: file) {
        answer = ["name": file.lastPathComponent, "bytes": FlutterStandardTypedData(bytes: data)]
      } else {
        answer = FlutterError(code: "read", message: "That file couldn't be read. Try it again.", details: nil)
      }
      DispatchQueue.main.async { result(answer) }
    }
  }

  /// Whether it lies in Ark's own folders: never delete the one somewhere else.
  private static func isOurs(_ file: URL) -> Bool {
    let at = file.resolvingSymlinksInPath().path
    let own = [FileManager.default.temporaryDirectory] + FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).map { $0.appendingPathComponent("Inbox") }
    return own.contains { at.hasPrefix($0.resolvingSymlinksInPath().path + "/") }
  }

  private func pick(_ kind: String?, _ result: @escaping FlutterResult) {
    guard let on = top() else { return result(nil) }
    picking?(nil)
    picking = result
    // Every file, as on Android: iOS greys out kinds it doesn't know, such as .jwpub.
    let list = UIDocumentPickerViewController(forOpeningContentTypes: kind == "sound" ? [.audio, .movie] : [.data], asCopy: true)
    list.delegate = self
    on.present(list, animated: true)
  }

  // Files that go out

  /// Where a file lies while it's handed over. Emptied before the next one, and at the start.
  private static let out = FileManager.default.temporaryDirectory.appendingPathComponent("out")

  private func lay(_ name: String, _ bytes: Data?, _ path: String?) throws -> URL {
    let files = FileManager.default, at = Ark.out.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
    try? files.removeItem(at: Ark.out)
    try files.createDirectory(at: Ark.out, withIntermediateDirectories: true)
    if let path = path { try files.copyItem(at: URL(fileURLWithPath: path), to: at) } else { try (bytes ?? Data()).write(to: at) }
    return at
  }

  private func save(_ name: String, _ bytes: Data?, _ path: String?, _ result: @escaping FlutterResult) {
    guard let on = top(), let file = try? lay(name, bytes, path) else {
      return result(FlutterError(code: "save", message: "The file couldn't be made. Is there room on this device?", details: nil))
    }
    saving?(false)
    saving = result
    let list = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    list.delegate = self
    on.present(list, animated: true)
  }

  private func share(_ name: String, _ bytes: Data, _ result: @escaping FlutterResult) {
    guard let on = top(), let file = try? lay(name, bytes, nil) else {
      return result(FlutterError(code: "share", message: "The file couldn't be shared. Save it instead.", details: nil))
    }
    let menu = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    menu.completionWithItemsHandler = { _, done, _, _ in result(done) }
    // An iPad shows it as a bubble, and crashes without a place to hang it on.
    if let bubble = menu.popoverPresentationController {
      bubble.sourceView = on.view
      bubble.sourceRect = CGRect(x: on.view.bounds.midX, y: on.view.bounds.midY, width: 1, height: 1)
      bubble.permittedArrowDirections = []
    }
    on.present(menu, animated: true)
  }

  private func print(_ name: String, _ bytes: Data, _ result: @escaping FlutterResult) {
    guard let on = top(), UIPrintInteractionController.isPrintingAvailable, UIPrintInteractionController.canPrint(bytes) else {
      return result(FlutterError(code: "print", message: "This device can't print. Save the PDF instead.", details: nil))
    }
    let how = UIPrintInfo(dictionary: nil), window = UIPrintInteractionController.shared
    how.jobName = name
    how.outputType = .general
    window.printInfo = how
    window.printingItem = bytes
    if on.traitCollection.userInterfaceIdiom == .pad {
      window.present(from: CGRect(x: on.view.bounds.midX, y: on.view.bounds.midY, width: 1, height: 1), in: on.view, animated: true)
    } else {
      window.present(animated: true)
    }
    result(true)
  }

  // Photos

  private func photo(_ camera: Bool, _ result: @escaping FlutterResult) {
    guard let on = top() else { return result(nil) }
    if !camera {
      taking?(nil)
      taking = result
      var how = PHPickerConfiguration()
      how.filter = .images
      let list = PHPickerViewController(configuration: how)
      list.delegate = self
      list.presentationController?.delegate = self
      return on.present(list, animated: true)
    }
    if !UIImagePickerController.isSourceTypeAvailable(.camera) {
      return result(FlutterError(code: "photo", message: "This device has no camera that Ark can use.", details: nil))
    }
    AVCaptureDevice.requestAccess(for: .video) { may in
      DispatchQueue.main.async {
        guard may, let on = self.top() else {
          return result(FlutterError(code: "photo", message: "Ark may not use the camera. Allow it in Settings, Apps, Ark.", details: nil))
        }
        self.taking?(nil)
        self.taking = result
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = self
        on.present(camera, animated: true)
      }
    }
  }

  /// As JPEG: the iPhone's own kind (HEIC) can't be shown on every device.
  private func took(_ image: UIImage?) {
    let result = taking
    taking = nil
    DispatchQueue.global(qos: .userInitiated).async {
      let data = image?.jpegData(compressionQuality: 0.9)
      DispatchQueue.main.async { result?(data.map { ["name": "photo.jpg", "bytes": FlutterStandardTypedData(bytes: $0)] }) }
    }
  }

  // Reminders

  private func mayNotify(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { may, _ in DispatchQueue.main.async { result(may) } }
  }

  /// By the clock on the wall: seven stays seven in another time zone.
  private func remind(_ all: [[String: Any]], _ result: @escaping FlutterResult) {
    let centre = UNUserNotificationCenter.current()
    centre.removeAllPendingNotificationRequests()
    centre.removeAllDeliveredNotifications()
    for (n, one) in all.prefix(60).enumerated() {
      guard let w = one["when"] as? [Int], w.count == 5 else { continue }
      let what = UNMutableNotificationContent()
      what.title = one["title"] as? String ?? ""
      what.body = one["text"] as? String ?? ""
      what.sound = .default
      let on = DateComponents(calendar: Calendar(identifier: .gregorian), year: w[0], month: w[1], day: w[2], hour: w[3], minute: w[4])
      centre.add(UNNotificationRequest(identifier: "reading-\(n)", content: what, trigger: UNCalendarNotificationTrigger(dateMatching: on, repeats: false)))
    }
    result(nil)
  }

  // A locked Ark doesn't show in the app switcher.

  func sceneWillResignActive(_ scene: UIScene) {
    guard hides, cover == nil, let window = (scene as? UIWindowScene)?.windows.first else { return }
    let over = UIView(frame: window.bounds)
    over.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    over.backgroundColor = UIColor(named: "Ground") ?? .systemBackground
    window.addSubview(over)
    cover = over
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    cover?.removeFromSuperview()
    cover = nil
  }

  /// What's on top now, to show something over it.
  private func top() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var on = (scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first)?.rootViewController
    while let next = on?.presentedViewController, !next.isBeingDismissed { on = next }
    return on
  }
}

extension Ark: UIDocumentPickerDelegate {
  func documentPicker(_ list: UIDocumentPickerViewController, didPickDocumentsAt files: [URL]) {
    if let result = saving {
      saving = nil
      result(true)
    } else if let result = picking {
      picking = nil
      if let file = files.first { read(file, result) } else { result(nil) }
    }
  }

  func documentPickerWasCancelled(_ list: UIDocumentPickerViewController) {
    saving?(false)
    picking?(nil)
    saving = nil
    picking = nil
  }
}

extension Ark: PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
  func picker(_ list: PHPickerViewController, didFinishPicking all: [PHPickerResult]) {
    list.dismiss(animated: true)
    guard let one = all.first?.itemProvider else { return took(nil) }
    // These two may move or be see-through, which a JPEG can't.
    if let kind = [UTType.gif, UTType.png].first(where: { one.hasItemConformingToTypeIdentifier($0.identifier) }) {
      one.loadDataRepresentation(forTypeIdentifier: kind.identifier) { data, _ in
        DispatchQueue.main.async {
          self.taking?(data.map { ["name": "photo", "bytes": FlutterStandardTypedData(bytes: $0)] })
          self.taking = nil
        }
      }
    } else {
      one.loadObject(ofClass: UIImage.self) { image, _ in
        DispatchQueue.main.async {
          if let image = image as? UIImage { return self.took(image) }
          self.taking?(FlutterError(code: "photo", message: "That photo couldn't be read. Try it again.", details: nil))
          self.taking = nil
        }
      }
    }
  }

  // Pulled down instead of cancelled.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { took(nil) }
}

extension Ark: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  func imagePickerController(_ camera: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
    camera.dismiss(animated: true)
    took(info[.originalImage] as? UIImage)
  }

  func imagePickerControllerDidCancel(_ camera: UIImagePickerController) {
    camera.dismiss(animated: true)
    took(nil)
  }
}

extension Ark: UNUserNotificationCenterDelegate {
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    done([.banner, .sound])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
    if listening { line?.invokeMethod("reminded", arguments: nil) } else { reminded = true }
    done()
  }
}
