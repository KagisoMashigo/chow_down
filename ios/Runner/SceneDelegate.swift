import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    openDocuments(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    openDocuments(URLContexts)
  }

  private func openDocuments(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first(where: { $0.url.isFileURL })?.url else { return }
    (UIApplication.shared.delegate as? AppDelegate)?.open(document: url)
  }
}
