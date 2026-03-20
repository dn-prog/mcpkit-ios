// MCPKit — Swift-native MCP Server Framework
// Copyright © 2026 NOCTA DEV LLC. MIT License.

import Foundation

// MARK: - Protocol Definitions

/// Attach to a protocol to auto-generate MCP server registration.
@attached(peer, names: suffixed(MCPRegistration))
public macro MCPServer() = #externalMacro(module: "MCPKitMacros", type: "MCPServerMacro")

/// Marks a function as an MCP tool with metadata.
@attached(peer)
public macro MCPTool(description: String) = #externalMacro(module: "MCPKitMacros", type: "MCPToolMacro")

// MARK: - Core Types

/// Represents a registered MCP tool.
public struct MCPToolDefinition: Sendable {
    public let name: String
    public let description: String
    public let inputSchema: JSONSchema
    public let handler: @Sendable (JSONValue) async throws -> JSONValue
    
    public init(
        name: String,
        description: String,
        inputSchema: JSONSchema,
        handler: @escaping @Sendable (JSONValue) async throws -> JSONValue
    ) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.handler = handler
    }
}

/// Lightweight JSON Schema representation for tool input/output.
public indirect enum JSONSchema: Sendable, Codable {
    case object(properties: [String: JSONSchema], required: [String])
    case string
    case number
    case integer
    case boolean
    case array(items: JSONSchema)
    case date
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .object(let props, let req):
            try container.encode("object", forKey: .type)
            try container.encode(props, forKey: .properties)
            try container.encode(req, forKey: .required)
        case .string:
            try container.encode("string", forKey: .type)
        case .number:
            try container.encode("number", forKey: .type)
        case .integer:
            try container.encode("integer", forKey: .type)
        case .boolean:
            try container.encode("boolean", forKey: .type)
        case .array(let items):
            try container.encode("array", forKey: .type)
            try container.encode(items, forKey: .items)
        case .date:
            try container.encode("string", forKey: .type)
            try container.encode("date-time", forKey: .format)
        }
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "object":
            let props = try container.decode([String: JSONSchema].self, forKey: .properties)
            let req = try container.decodeIfPresent([String].self, forKey: .required) ?? []
            self = .object(properties: props, required: req)
        case "string":
            if let format = try? container.decode(String.self, forKey: .format), format == "date-time" {
                self = .date
            } else {
                self = .string
            }
        case "number": self = .number
        case "integer": self = .integer
        case "boolean": self = .boolean
        case "array":
            let items = try container.decode(JSONSchema.self, forKey: .items)
            self = .array(items: items)
        default:
            self = .string
        }
    }
    
    private enum CodingKeys: String, CodingKey {
        case type, properties, required, items, format
    }
}

/// Simple JSON value type for tool I/O.
public enum JSONValue: Sendable, Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let v): try container.encode(v)
        case .int(let v): try container.encode(v)
        case .double(let v): try container.encode(v)
        case .string(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        }
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let v = try? container.decode(Bool.self) { self = .bool(v) }
        else if let v = try? container.decode(Int.self) { self = .int(v) }
        else if let v = try? container.decode(Double.self) { self = .double(v) }
        else if let v = try? container.decode(String.self) { self = .string(v) }
        else if let v = try? container.decode([JSONValue].self) { self = .array(v) }
        else if let v = try? container.decode([String: JSONValue].self) { self = .object(v) }
        else { self = .null }
    }
    
    public subscript(key: String) -> JSONValue? {
        guard case .object(let dict) = self else { return nil }
        return dict[key]
    }
    
    public var stringValue: String? {
        guard case .string(let v) = self else { return nil }
        return v
    }
    
    public var intValue: Int? {
        guard case .int(let v) = self else { return nil }
        return v
    }
    
    public var doubleValue: Double? {
        switch self {
        case .double(let v): return v
        case .int(let v): return Double(v)
        default: return nil
        }
    }
}

// MARK: - JSON-RPC 2.0

public struct JSONRPCRequest: Codable, Sendable {
    public let jsonrpc: String
    public let id: JSONValue?
    public let method: String
    public let params: JSONValue?
}

public struct JSONRPCResponse: Codable, Sendable {
    public let jsonrpc: String
    public let id: JSONValue?
    public let result: JSONValue?
    public let error: JSONRPCError?
    
    public init(id: JSONValue?, result: JSONValue) {
        self.jsonrpc = "2.0"
        self.id = id
        self.result = result
        self.error = nil
    }
    
    public init(id: JSONValue?, error: JSONRPCError) {
        self.jsonrpc = "2.0"
        self.id = id
        self.result = nil
        self.error = error
    }
}

public struct JSONRPCError: Codable, Sendable {
    public let code: Int
    public let message: String
    public let data: JSONValue?
    
    public static func methodNotFound(_ method: String) -> JSONRPCError {
        JSONRPCError(code: -32601, message: "Method not found: \(method)", data: nil)
    }
    
    public static func internalError(_ msg: String) -> JSONRPCError {
        JSONRPCError(code: -32603, message: msg, data: nil)
    }
}

// MARK: - MCP Server

/// The core MCP server that manages tool registration and JSON-RPC dispatch.
public actor MCPServer {
    private var tools: [String: MCPToolDefinition] = [:]
    private let name: String
    private let version: String
    
    public init(name: String, version: String = "1.0.0") {
        self.name = name
        self.version = version
    }
    
    /// Register a tool with the server.
    public func register(_ tool: MCPToolDefinition) {
        tools[tool.name] = tool
    }
    
    /// Register multiple tools at once.
    public func register(_ toolList: [MCPToolDefinition]) {
        for tool in toolList {
            tools[tool.name] = tool
        }
    }
    
    /// Handle an incoming JSON-RPC request.
    public func handle(_ request: JSONRPCRequest) async -> JSONRPCResponse {
        switch request.method {
        case "initialize":
            return JSONRPCResponse(id: request.id, result: .object([
                "protocolVersion": .string("2024-11-05"),
                "capabilities": .object([
                    "tools": .object([:])
                ]),
                "serverInfo": .object([
                    "name": .string(name),
                    "version": .string(version)
                ])
            ]))
            
        case "tools/list":
            let toolList = tools.values.map { tool -> JSONValue in
                let encoder = JSONEncoder()
                let schemaData = (try? encoder.encode(tool.inputSchema)) ?? Data()
                let schemaValue = (try? JSONDecoder().decode(JSONValue.self, from: schemaData)) ?? .object([:])
                return .object([
                    "name": .string(tool.name),
                    "description": .string(tool.description),
                    "inputSchema": schemaValue
                ])
            }
            return JSONRPCResponse(id: request.id, result: .object([
                "tools": .array(toolList)
            ]))
            
        case "tools/call":
            guard let params = request.params,
                  let toolName = params["name"]?.stringValue else {
                return JSONRPCResponse(id: request.id, error: .internalError("Missing tool name"))
            }
            
            guard let tool = tools[toolName] else {
                return JSONRPCResponse(id: request.id, error: .methodNotFound(toolName))
            }
            
            let arguments = params["arguments"] ?? .object([:])
            
            do {
                let result = try await tool.handler(arguments)
                return JSONRPCResponse(id: request.id, result: .object([
                    "content": .array([
                        .object([
                            "type": .string("text"),
                            "text": .string(String(describing: result))
                        ])
                    ])
                ]))
            } catch {
                return JSONRPCResponse(id: request.id, error: .internalError(error.localizedDescription))
            }
            
        default:
            return JSONRPCResponse(id: request.id, error: .methodNotFound(request.method))
        }
    }
    
    /// Run the server on stdio (for CLI/pipe-based MCP transport).
    public func runStdio() async {
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        
        while let line = readLine() {
            guard let data = line.data(using: .utf8),
                  let request = try? decoder.decode(JSONRPCRequest.self, from: data) else {
                continue
            }
            
            let response = await handle(request)
            
            if let responseData = try? encoder.encode(response),
               let responseString = String(data: responseData, encoding: .utf8) {
                print(responseString)
                fflush(stdout)
            }
        }
    }
}
