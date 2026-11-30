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
