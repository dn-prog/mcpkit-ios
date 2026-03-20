// MCPKit Macro Implementations
// Placeholder — full macro expansion requires swift-syntax compilation.
// This defines the macro entry points.

import SwiftCompilerPlugin
import SwiftSyntaxMacros
import SwiftSyntax

// MARK: - @MCPServer Macro

/// Generates MCP tool registration code for a protocol.
public struct MCPServerMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        // TODO: Generate MCPRegistration struct that:
        // 1. Discovers all @MCPTool functions in the protocol
        // 2. Generates MCPToolDefinition array
        // 3. Maps Swift types → JSONSchema
        // 4. Wires handler closures to protocol methods
        return []
    }
}

// MARK: - @MCPTool Macro

/// Marks a function as an MCP-exposed tool.
public struct MCPToolMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        // Marker only — actual code gen happens in @MCPServer
        return []
    }
}

// MARK: - Plugin Registration

@main
struct MCPKitMacroPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        MCPServerMacro.self,
        MCPToolMacro.self,
    ]
}
