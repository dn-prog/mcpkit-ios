// MCPKit Manual Test Runner
// Run with: swift run RunTests (from package root after adding executable target)

import Foundation
@testable import MCPKit
@testable import MCPKitHealth

#if canImport(HealthKit)
import HealthKit
#endif

@main
struct TestRunner {
    static func main() async {
        print("🧪 MCPKit Test Suite")
        print("=" * 60)
        
        var passed = 0
        var failed = 0
        
        // MCPServer Tests
        print("\n📦 MCPServer Tests")
        print("-" * 60)
        
        do {
            try await testToolRegistration()
            passed += 1
            print("✅ Tool registration")
        } catch {
            failed += 1
            print("❌ Tool registration: \(error)")
        }
        
        do {
            try await testBulkToolRegistration()
            passed += 1
            print("✅ Bulk tool registration")
        } catch {
            failed += 1
            print("❌ Bulk tool registration: \(error)")
        }
        
        do {
            try await testInitializeRequest()
            passed += 1
            print("✅ Initialize request")
        } catch {
            failed += 1
            print("❌ Initialize request: \(error)")
        }
        
        do {
            try await testToolsListRequest()
            passed += 1
            print("✅ Tools list request")
        } catch {
            failed += 1
            print("❌ Tools list request: \(error)")
        }
        
        do {
            try await testToolCallSuccess()
            passed += 1
            print("✅ Tool call success")
        } catch {
            failed += 1
            print("❌ Tool call success: \(error)")
        }
        
        do {
            try await testToolNotFound()
            passed += 1
            print("✅ Tool not found error")
        } catch {
            failed += 1
            print("❌ Tool not found error: \(error)")
        }
        
        do {
            try await testInvalidMethodName()
            passed += 1
            print("✅ Invalid method name error")
        } catch {
            failed += 1
            print("❌ Invalid method name error: \(error)")
        }
        
        do {
            try await testMissingToolName()
            passed += 1
            print("✅ Missing tool name error")
        } catch {
            failed += 1
            print("❌ Missing tool name error: \(error)")
        }
        
        do {
            try await testToolHandlerError()
            passed += 1
            print("✅ Tool handler error")
        } catch {
            failed += 1
            print("❌ Tool handler error: \(error)")
        }
        
        do {
            try await testConcurrentToolCalls()
            passed += 1
            print("✅ Concurrent tool calls")
        } catch {
            failed += 1
            print("❌ Concurrent tool calls: \(error)")
        }
        
        do {
            try testJSONValueOperations()
            passed += 1
            print("✅ JSONValue operations")
        } catch {
            failed += 1
            print("❌ JSONValue operations: \(error)")
        }
        
        do {
            try testJSONSchemaEncodeDecode()
            passed += 1
            print("✅ JSONSchema encode/decode")
        } catch {
            failed += 1
            print("❌ JSONSchema encode/decode: \(error)")
        }
        
        // HealthKit Tests
        print("\n🏥 HealthKit Tool Pack Tests")
        print("-" * 60)
        
        #if canImport(HealthKit)
        let healthStore = HKHealthStore()
        
        do {
            try testHealthToolsRegistration(healthStore)
            passed += 1
            print("✅ HealthTools registration")
        } catch {
            failed += 1
            print("❌ HealthTools registration: \(error)")
        }
        
        do {
            try testStepsToolSchema(healthStore)
            passed += 1
            print("✅ Steps tool schema")
        } catch {
            failed += 1
            print("❌ Steps tool schema: \(error)")
        }
        
        do {
            try testHeartRateToolSchema(healthStore)
            passed += 1
            print("✅ Heart rate tool schema")
        } catch {
            failed += 1
            print("❌ Heart rate tool schema: \(error)")
        }
        
        do {
            try testMCPKitErrors()
            passed += 1
            print("✅ MCPKitError types")
        } catch {
            failed += 1
            print("❌ MCPKitError types: \(error)")
        }
        
        do {
            try await testHealthToolsIntegration(healthStore)
            passed += 1
            print("✅ HealthTools + MCPServer integration")
        } catch {
            failed += 1
            print("❌ HealthTools + MCPServer integration: \(error)")
        }
        #else
        print("⚠️  HealthKit not available on this platform")
        #endif
        
        // Summary
        print("\n" + "=" * 60)
        print("📊 Test Summary")
        print("-" * 60)
        print("✅ Passed: \(passed)")
        print("❌ Failed: \(failed)")
        print("📈 Total:  \(passed + failed)")
        print("=" * 60)
        
        if failed > 0 {
            exit(1)
        }
    }
}

// MARK: - Test Functions

func testToolRegistration() async throws {
    let server = MCPServer(name: "TestServer", version: "1.0.0")
    let tool = MCPToolDefinition(
        name: "test_tool",
        description: "A test tool",
        inputSchema: .object(properties: [:], required: []),
        handler: { _ in .string("OK") }
    )
    
    await server.register(tool)
    
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
    let response = await server.handle(request)
    
    guard let result = response.result,
          case .object(let obj) = result,
          case .array(let tools) = obj["tools"],
          tools.count == 1 else {
        throw TestError("Tool registration failed")
    }
}

func testBulkToolRegistration() async throws {
    let server = MCPServer(name: "TestServer")
    let tools = [
        MCPToolDefinition(name: "tool1", description: "First", inputSchema: .string, handler: { _ in .null }),
        MCPToolDefinition(name: "tool2", description: "Second", inputSchema: .integer, handler: { _ in .null }),
        MCPToolDefinition(name: "tool3", description: "Third", inputSchema: .boolean, handler: { _ in .null })
    ]
    
    await server.register(tools)
    
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
    let response = await server.handle(request)
    
    guard let result = response.result,
          case .object(let obj) = result,
          case .array(let toolList) = obj["tools"],
          toolList.count == 3 else {
        throw TestError("Bulk registration failed")
    }
}

func testInitializeRequest() async throws {
    let server = MCPServer(name: "TestServer", version: "2.0.0")
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(42), method: "initialize", params: nil)
    let response = await server.handle(request)
    
    guard response.error == nil,
          let result = response.result,
          case .object(let obj) = result,
          obj["protocolVersion"] != nil,
          case .object(let serverInfo) = obj["serverInfo"],
          case .string(let name) = serverInfo["name"],
          case .string(let version) = serverInfo["version"],
          name == "TestServer",
          version == "2.0.0" else {
        throw TestError("Initialize request failed")
    }
}

func testToolsListRequest() async throws {
    let server = MCPServer(name: "TestServer")
    await server.register([
        MCPToolDefinition(name: "echo", description: "Echo", inputSchema: .string, handler: { $0 }),
        MCPToolDefinition(name: "double", description: "Double", inputSchema: .integer, handler: { _ in .null })
    ])
    
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
    let response = await server.handle(request)
    
    guard response.error == nil,
          let result = response.result,
          case .object(let obj) = result,
          case .array(let tools) = obj["tools"],
          tools.count == 2 else {
        throw TestError("Tools list failed")
    }
}

func testToolCallSuccess() async throws {
    let server = MCPServer(name: "TestServer")
    let tool = MCPToolDefinition(
        name: "echo",
        description: "Echo",
        inputSchema: .object(properties: ["message": .string], required: ["message"]),
        handler: { input in input["message"] ?? .null }
    )
    
    await server.register(tool)
    
    let request = JSONRPCRequest(
        jsonrpc: "2.0",
        id: .int(5),
        method: "tools/call",
        params: .object([
            "name": .string("echo"),
            "arguments": .object(["message": .string("Hello")])
        ])
    )
    
    let response = await server.handle(request)
    
    guard response.error == nil, response.result != nil else {
        throw TestError("Tool call failed")
    }
}

func testToolNotFound() async throws {
    let server = MCPServer(name: "TestServer")
    let request = JSONRPCRequest(
        jsonrpc: "2.0",
        id: .int(1),
        method: "tools/call",
        params: .object(["name": .string("nonexistent"), "arguments": .object([:])])
    )
    
    let response = await server.handle(request)
    
    guard response.result == nil,
          let error = response.error,
          error.code == -32601 else {
        throw TestError("Tool not found error incorrect")
    }
}

func testInvalidMethodName() async throws {
    let server = MCPServer(name: "TestServer")
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(99), method: "invalid/method", params: nil)
    let response = await server.handle(request)
    
    guard response.error?.code == -32601 else {
        throw TestError("Invalid method error incorrect")
    }
}

func testMissingToolName() async throws {
    let server = MCPServer(name: "TestServer")
    let request = JSONRPCRequest(
        jsonrpc: "2.0",
        id: .int(1),
        method: "tools/call",
        params: .object(["arguments": .object([:])])
    )
    
    let response = await server.handle(request)
    
    guard response.error?.code == -32603 else {
        throw TestError("Missing tool name error incorrect")
    }
}

func testToolHandlerError() async throws {
    let server = MCPServer(name: "TestServer")
    struct CustomError: Error {}
    
    let tool = MCPToolDefinition(
        name: "failing",
        description: "Fails",
        inputSchema: .object(properties: [:], required: []),
        handler: { _ in throw CustomError() }
    )
    
    await server.register(tool)
    
    let request = JSONRPCRequest(
        jsonrpc: "2.0",
        id: .int(10),
        method: "tools/call",
        params: .object(["name": .string("failing"), "arguments": .object([:])])
    )
    
    let response = await server.handle(request)
    
    guard response.error?.code == -32603 else {
        throw TestError("Tool handler error incorrect")
    }
}

func testConcurrentToolCalls() async throws {
    let server = MCPServer(name: "TestServer")
    let tool = MCPToolDefinition(
        name: "delay",
        description: "Delays",
        inputSchema: .object(properties: ["value": .integer], required: ["value"]),
        handler: { input in
            try await Task.sleep(nanoseconds: 10_000_000)
            return input["value"] ?? .null
        }
    )
    
    await server.register(tool)
    
    let successCount = await withTaskGroup(of: Bool.self) { group in
        for i in 0..<10 {
            group.addTask {
                let request = JSONRPCRequest(
                    jsonrpc: "2.0",
                    id: .int(i),
                    method: "tools/call",
                    params: .object(["name": .string("delay"), "arguments": .object(["value": .int(i)])])
                )
                let response = await server.handle(request)
                return response.error == nil
            }
        }
        
        var count = 0
        for await success in group {
            if success { count += 1 }
        }
        return count
    }
    
    guard successCount == 10 else {
        throw TestError("Concurrent calls failed: \(successCount)/10 succeeded")
    }
}

func testJSONValueOperations() throws {
    let obj = JSONValue.object([
        "name": .string("test"),
        "count": .int(42)
    ])
    
    guard obj["name"]?.stringValue == "test",
          obj["count"]?.intValue == 42,
          obj["missing"] == nil else {
        throw TestError("JSONValue operations failed")
    }
    
    let intVal = JSONValue.int(100)
    guard intVal.intValue == 100,
          intVal.doubleValue == 100.0 else {
        throw TestError("JSONValue conversions failed")
    }
}

func testJSONSchemaEncodeDecode() throws {
    let schema = JSONSchema.object(
        properties: [
            "name": .string,
            "age": .integer,
            "tags": .array(items: .string)
        ],
        required: ["name", "age"]
    )
    
    let data = try JSONEncoder().encode(schema)
    let decoded = try JSONDecoder().decode(JSONSchema.self, from: data)
    
    guard case .object(let props, let req) = decoded,
          props.count == 3,
          req.count == 2,
          req.contains("name"),
          req.contains("age") else {
        throw TestError("JSONSchema encode/decode failed")
    }
}

#if canImport(HealthKit)
import HealthKit

func testHealthToolsRegistration(_ store: HKHealthStore) throws {
    let tools = HealthTools.allTools(store: store)
    
    guard tools.count == 4,
          tools.map(\.name).contains("health_get_steps"),
          tools.map(\.name).contains("health_get_heart_rate"),
          tools.map(\.name).contains("health_get_sleep"),
          tools.map(\.name).contains("health_get_workouts") else {
        throw TestError("HealthTools registration failed")
    }
}

func testStepsToolSchema(_ store: HKHealthStore) throws {
    let tool = HealthTools.stepsTool(store: store)
    
    guard tool.name == "health_get_steps",
          !tool.description.isEmpty,
          case .object(let props, let req) = tool.inputSchema,
          props["from"] != nil,
          props["to"] != nil,
          req.count == 2 else {
        throw TestError("Steps tool schema failed")
    }
}

func testHeartRateToolSchema(_ store: HKHealthStore) throws {
    let tool = HealthTools.heartRateTool(store: store)
    
    guard tool.name == "health_get_heart_rate",
          !tool.description.isEmpty,
          case .object(let props, let req) = tool.inputSchema,
          props["from"] != nil,
          props["to"] != nil,
          req == ["from", "to"] else {
        throw TestError("Heart rate tool schema failed")
    }
}

func testMCPKitErrors() throws {
    let err1 = MCPKitError.invalidInput("test")
    let err2 = MCPKitError.noData("test")
    let err3 = MCPKitError.unauthorized("test")
    
    guard err1.errorDescription?.contains("Invalid input") == true,
          err2.errorDescription?.contains("No data") == true,
          err3.errorDescription?.contains("Unauthorized") == true else {
        throw TestError("MCPKitError descriptions failed")
    }
}

func testHealthToolsIntegration(_ store: HKHealthStore) async throws {
    let server = MCPServer(name: "HealthServer")
    let tools = HealthTools.allTools(store: store)
    
    await server.register(tools)
    
    let request = JSONRPCRequest(jsonrpc: "2.0", id: .int(1), method: "tools/list", params: nil)
    let response = await server.handle(request)
    
    guard let result = response.result,
          case .object(let obj) = result,
          case .array(let toolList) = obj["tools"],
          toolList.count == 4 else {
        throw TestError("HealthTools integration failed")
    }
}
#endif

struct TestError: Error {
    let message: String
    init(_ message: String) {
        self.message = message
    }
}

extension TestError: LocalizedError {
    var errorDescription: String? { message }
}

// Operator overload for string repetition
func * (string: String, count: Int) -> String {
    String(repeating: string, count: count)
}
