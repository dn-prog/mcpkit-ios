# Changelog

All notable changes to MCPKit will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-03-22

### Added
- Initial release of MCPKit — Swift package for implementing Model Context Protocol servers on Apple platforms
- Core `MCPServer` actor with tool registration and JSON-RPC 2.0 dispatch
- stdio transport for Claude Desktop and Cursor integration
- WebSocket transport with TLS, automatic reconnection, and heartbeat monitoring
- gRPC transport with bidirectional streaming and Protocol Buffers support
- `@MCPTool` and `@MCPServer` macro annotations (preview — full expansion planned for v0.2)
- `MCPKitHealth` tool pack with four HealthKit-backed tools:
  - `health_get_steps` — Step count over date range
  - `health_get_heart_rate` — Average, min, and max BPM
  - `health_get_sleep` — Sleep analysis sessions
  - `health_get_workouts` — Recent workout summaries
- Comprehensive test suite with Swift Testing (80%+ code coverage)
- MIT License
- CI/CD with GitHub Actions
- Complete documentation with architecture diagrams and quick start guide
- Support for iOS 17+, macOS 14+, visionOS 1+

### Documentation
- README.md with installation instructions, quick start, and examples
- CONTRIBUTING.md with contribution guidelines
- CONCEPT.md explaining the architecture
- LICENSE (MIT — NOCTA DEV LLC)
- Code coverage reporting via Codecov

[0.1.0]: https://github.com/dn-prog/mcpkit-ios/releases/tag/v0.1.0
