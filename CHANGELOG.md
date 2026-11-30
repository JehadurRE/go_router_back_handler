# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.3] - 2026-11-30

### Changed
- Expanded go_router dependency range from `>=13.0.0 <18.0.0` to `>=13.0.0 <19.0.0` (supports go_router 18.x)
- Example app now accepts go_router 13.x through 18.x

### Fixed
- `dispose()` now unregisters the MethodChannel handler, so a back press after dispose falls back to the native default instead of being silently swallowed
- `dispose()` debug log now actually prints when `debugMode` was on
- Back presses that arrive while the handler is not configured reply `notImplemented`, so `MainActivity` falls back to `finish()`

### Added
- Widget tests for back navigation via the channel, re-initialization after a fresh start (process death), and dispose behavior
- README section on process death / app restore

### Maintenance
- Resolved static analysis infos reported by pub.dev on Flutter 3.47+ (`back_handler_config.dart` now imports `widgets.dart`; the remaining `material.dart` imports are kept, with an ignore, so Flutter versions before 3.47 stay supported)

## [1.0.2] - 2024-04-12

### Fixed
- Replaced deprecated `withOpacity()` with `withValues(alpha:)` for Flutter 3.27+
- Fixes pub.dev analysis warnings
- Improves pub points score to 160/160

## [1.0.1] - 2024-04-12

### Changed
- **Compatibility Update**: Expanded go_router dependency range from `^13.0.0` to `>=13.0.0 <18.0.0`
- Now supports go_router versions 13.x through 17.x
- No breaking changes - fully backward compatible with 1.0.0

## [1.0.0] - 2024-04-12

### Added
- Initial release of go_router_back_handler
- Native Android MethodChannel integration for back button handling
- Smart route detection and parent finding
- Customizable exit confirmation dialog with modern design
- Sequential flow support for registration/wizard flows
- Dynamic route handling for parameterized routes
- Configurable double-tap to exit pattern
- Debug mode with detailed logging
- Custom toast and dialog support
- Comprehensive documentation and examples
- Full test coverage

### Features
- Works on ALL routes including root routes (solves PopScope limitation)
- Zero configuration with sensible defaults
- Highly customizable via BackHandlerConfig
- Production-ready and battle-tested
- Type-safe API with full Dart type safety

### Documentation
- Comprehensive README with quick start guide
- API documentation with examples
- Troubleshooting guide
- Contributing guidelines
- MIT License

## Roadmap

### Planned
- iOS support (future release)
- Web support (future release)
- Additional customization options
- Performance optimizations
- More example apps
