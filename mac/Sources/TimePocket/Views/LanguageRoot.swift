import SwiftUI

/// Apply the interface locale to controls without replacing their SwiftUI identities.
struct LanguageRoot<Content: View>: View {
    @ObservedObject var store: FocusStore
    let content: Content
    var body: some View {
        content.environment(\.locale,store.language.locale)
    }
}
