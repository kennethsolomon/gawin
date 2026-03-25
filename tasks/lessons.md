# Lessons Learned

<!-- Append-only. Never overwrite. -->

### [2026-03-24] Optional ViewModel with .task causes blank pages
**Mistake:** Used `@State private var viewModel: SomeViewModel?` with `.task { viewModel = ... }` pattern. Views rendered blank because the optional was nil and `Group { if let vm = viewModel { ... } }` showed nothing.
**Root cause:** The `.task` modifier may not fire reliably in all SwiftUI lifecycle scenarios (TabView lazy loading, sheet presentation). The optional ViewModel pattern is fragile.
**Prevention:** Use `@Query` for data fetching in SwiftData views. It's reactive, always available, and the idiomatic SwiftData approach. Only use ViewModels for complex stateful logic (parsing, autocomplete), and initialize them eagerly, not optionally.
