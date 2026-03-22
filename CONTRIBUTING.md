# Contributing to MCPKit

Thank you for your interest in contributing to MCPKit! We welcome contributions from the community.

## Getting Started

1. Fork the repository
2. Clone your fork: `git clone https://github.com/YOUR_USERNAME/mcpkit-ios.git`
3. Create a feature branch: `git checkout -b feature/your-feature-name`
4. Make your changes
5. Run tests: `swift test`
6. Commit your changes: `git commit -am 'Add some feature'`
7. Push to your fork: `git push origin feature/your-feature-name`
8. Open a Pull Request

## Code Style

- Follow Swift API Design Guidelines
- Use Swift 6 strict concurrency (`Sendable`, `actor`, etc.)
- Add tests for new functionality
- Update documentation for API changes
- Keep dependencies minimal (zero third-party dependencies)

## Testing

All new features and bug fixes should include tests:

```bash
swift test                    # Run all tests
swift test --filter MCPKitTests # Run specific test suite
```

## Documentation

- Use DocC-style comments for public APIs
- Update README.md if adding user-facing features
- Keep code examples working and up-to-date

## Tool Packs

When contributing a new tool pack (e.g., `MCPKitContacts`):

1. Create a new target in `Package.swift`
2. Add a `Tools` struct with factory methods
3. Include at least 3 tests per tool
4. Document all parameters in the README
5. Ensure proper error handling for denied permissions

## Pull Request Guidelines

- Keep PRs focused on a single feature or fix
- Write a clear description of the problem and solution
- Reference related issues (e.g., "Fixes #123")
- Ensure all tests pass
- Update README.md with new tool pack documentation

## Questions?

Open an issue or reach out via [GitHub Discussions](https://github.com/dn-prog/mcpkit-ios/discussions).

## License

By contributing, you agree that your contributions will be licensed under the MIT License.
