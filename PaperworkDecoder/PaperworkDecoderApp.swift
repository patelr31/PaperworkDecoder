import SwiftUI
import FirebaseCore
import FirebaseAppCheck

@main
struct PaperworkDecoderApp: App {
  init() {
    // Firebase AI Logic requires App Check. Debug builds use the debug provider; the token can be
    // supplied with the FIRAAppCheckDebugToken environment variable or copied from the console log
    // and registered under Firebase console > App Check > Apps > Manage debug tokens.
    #if DEBUG
      // Local test builds on a real phone: use the App Check debug token registered in the Firebase
      // console. The file is git-ignored and only exists on the developer's machine.
      if let url = Bundle.main.url(forResource: "AppCheckDebugToken", withExtension: "txt"),
         let token = try? String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
         !token.isEmpty {
        UserDefaults.standard.set(token, forKey: "GACAppCheckDebugToken")
      }
      AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
    #else
      AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
    #endif
    if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
      FirebaseApp.configure()
    }
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}

/// App Attest provider for release builds.
final class AppAttestProviderFactory: NSObject, AppCheckProviderFactory {
  func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
    AppAttestProvider(app: app)
  }
}
