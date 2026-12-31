# GamePort Play 2.9.0

GamePort Play brings a SwiftUI game library and an IPA manager into one iPhone app. This unofficial build integrates [LiveContainer](https://github.com/LiveContainer/LiveContainer/tree/527ea7ec64b4a2ac9de4016cc7d20969a32e81f1) at a pinned revision. The Play tab requests JIT-less launch for compatible games. There is no guarantee that every IPA works.

- **Device** — iPhone ARM64, iOS 18 or newer. Each guest may require a newer system.
- **Build** — [GitHub Actions](https://github.com/fastlick/GamePortPlay/actions/workflows/play.yml) produces an unsigned IPA and corresponding source archive. You must sign the host and configure JIT-less signing.
- **Usage** — [Hướng dẫn và cách build](GamePortPlay/README.md).
- **Trust** — Only import trusted IPAs you have permission to use. Guests share the host security boundary. No guest executables or signing identities are included.
- **License** — [AGPL-3.0](LICENSE). Upstream authors retain their copyrights.
