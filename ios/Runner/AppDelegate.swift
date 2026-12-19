import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nativeChannel: FlutterMethodChannel?
  private let downloadDelegate = NativeFileDownloadDelegate()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeFileDownload") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "dev.baolive/native",
      binaryMessenger: registrar.messenger()
    )
    nativeChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "downloadServerFile" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self else {
        result(FlutterError(code: "download_failed", message: "Download service unavailable.", details: nil))
        return
      }
      self.downloadDelegate.download(arguments: call.arguments, result: result)
    }
  }
}

// Retained by AppDelegate: both URLSession and the export picker outlive the
// method-channel handler. All operation/UI state and Flutter results use main.
private final class NativeFileDownloadDelegate: NSObject, URLSessionTaskDelegate,
  UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  private var pendingResult: FlutterResult?
  private var session: URLSession?
  private var downloadTask: URLSessionDownloadTask?
  private var temporaryDirectory: URL?
  private var documentPicker: UIDocumentPickerViewController?

  func download(arguments: Any?, result: @escaping FlutterResult) {
    guard pendingResult == nil else {
      result(FlutterError(code: "download_busy", message: "Finish the current file export first.", details: nil))
      return
    }
    guard let arguments = arguments as? [String: Any],
      let urlString = arguments["url"] as? String,
      let components = URLComponents(string: urlString),
      let scheme = components.scheme?.lowercased(),
      scheme == "http" || scheme == "https",
      let host = components.host, !host.isEmpty,
      components.user == nil, components.password == nil,
      components.port == nil || (1...65535).contains(components.port!),
      let url = components.url,
      let authorization = arguments["authorization"] as? String,
      !authorization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      !authorization.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
      let fileName = arguments["fileName"] as? String
    else {
      result(FlutterError(code: "invalid_arguments", message: "A valid HTTP/HTTPS URL without user info, Authorization header and file name are required.", details: nil))
      return
    }

    let replacedName = String(fileName.unicodeScalars.map { scalar -> Character in
      if scalar == "/" || scalar == "\\" || CharacterSet.controlCharacters.contains(scalar) {
        return "_"
      }
      return Character(String(scalar))
    })
    let trimmedName = replacedName.trimmingCharacters(
      in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
    )
    let safeName = trimmedName.isEmpty ? "download" : trimmedName
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("baolive-download-\(UUID().uuidString)", isDirectory: true)
    let destination = directory.appendingPathComponent(safeName, isDirectory: false)
    pendingResult = result
    temporaryDirectory = directory
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    } catch {
      finish(error: FlutterError(code: "download_failed", message: "Could not prepare a temporary file.", details: nil))
      return
    }

    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.timeoutIntervalForRequest = 60
    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    self.session = session
    var request = URLRequest(url: url)
    request.setValue(authorization, forHTTPHeaderField: "Authorization")
    let task = session.downloadTask(with: request) { [weak self] location, response, error in
      // URLSession owns `location` only until this callback returns: move it to
      // our private staging directory before dispatching presentation to main.
      var failure: FlutterError?
      if error != nil {
        failure = FlutterError(code: "download_failed", message: "The file download failed.", details: nil)
      } else if let response = response as? HTTPURLResponse {
        if !(200...299).contains(response.statusCode) {
          failure = FlutterError(code: "http_error", message: "The server rejected the download.", details: ["statusCode": response.statusCode])
        } else if let location = location {
          do {
            try FileManager.default.moveItem(at: location, to: destination)
          } catch {
            failure = FlutterError(code: "download_failed", message: "Could not stage the downloaded file.", details: nil)
          }
        } else {
          failure = FlutterError(code: "download_failed", message: "The download returned no file.", details: nil)
        }
      } else {
        failure = FlutterError(code: "download_failed", message: "The server returned an invalid response.", details: nil)
      }
      if let location = location { try? FileManager.default.removeItem(at: location) }
      session.finishTasksAndInvalidate()
      DispatchQueue.main.async { [weak self] in
        guard let self = self else {
          try? FileManager.default.removeItem(at: directory)
          return
        }
        self.session = nil
        self.downloadTask = nil
        if let failure = failure {
          self.finish(error: failure)
        } else {
          self.presentExport(file: destination)
        }
      }
    }
    downloadTask = task
    task.resume()
  }

  // Never forward server credentials across origins or downgrade HTTPS on a
  // redirect. A rejected redirect is handled as a non-2xx HTTP response above.
  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let original = task.originalRequest?.url,
      let target = request.url,
      original.scheme?.lowercased() == target.scheme?.lowercased(),
      original.host?.lowercased() == target.host?.lowercased(),
      effectivePort(original) == effectivePort(target),
      target.user == nil, target.password == nil
    else {
      completionHandler(nil)
      return
    }
    var redirectedRequest = request
    redirectedRequest.setValue(
      task.originalRequest?.value(forHTTPHeaderField: "Authorization"),
      forHTTPHeaderField: "Authorization"
    )
    completionHandler(redirectedRequest)
  }

  private func effectivePort(_ url: URL) -> Int {
    return url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
  }

  private func presentExport(file: URL) {
    // With Flutter's implicit engine, AppDelegate.window may be nil. Resolve
    // the active scene's presenter instead of casting a root Flutter controller.
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
      .flatMap { $0.windows }
    guard var presenter = windows.first(where: { $0.isKeyWindow })?.rootViewController else {
      finish(error: FlutterError(code: "export_failed", message: "No active window is available for export.", details: nil))
      return
    }
    while let presented = presenter.presentedViewController {
      presenter = presented
    }
    guard presenter.viewIfLoaded?.window != nil,
      !presenter.isBeingDismissed, !presenter.isBeingPresented,
      !(presenter is UIAlertController), !(presenter is UIDocumentPickerViewController)
    else {
      finish(error: FlutterError(code: "export_failed", message: "The file export picker cannot be presented now.", details: nil))
      return
    }
    let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    picker.delegate = self
    documentPicker = picker
    picker.presentationController?.delegate = self
    presenter.present(picker, animated: true) { [weak self, weak picker] in
      guard let self = self, let picker = picker, self.documentPicker === picker else { return }
      picker.presentationController?.delegate = self
      if picker.presentingViewController == nil {
        self.finish(error: FlutterError(code: "export_failed", message: "Could not present the file export picker.", details: nil))
      }
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard documentPicker === controller else { return }
    guard !urls.isEmpty else {
      finish(error: FlutterError(code: "export_failed", message: "The file export returned no destination.", details: nil))
      return
    }
    finish(success: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    guard documentPicker === controller else { return }
    finish(success: false)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    guard let picker = documentPicker, presentationController.presentedViewController === picker else { return }
    finish(success: false)
  }

  private func finish(success: Bool = false, error: FlutterError? = nil) {
    let result = pendingResult
    pendingResult = nil
    downloadTask?.cancel()
    downloadTask = nil
    session?.invalidateAndCancel()
    session = nil
    documentPicker?.delegate = nil
    documentPicker?.presentationController?.delegate = nil
    documentPicker = nil
    if let directory = temporaryDirectory {
      try? FileManager.default.removeItem(at: directory)
    }
    temporaryDirectory = nil
    if let error = error {
      result?(error)
    } else {
      result?(success)
    }
  }
}
