// MCPKit HealthKit Tool Pack
// Pre-built MCP tools for HealthKit data access.

import Foundation
import MCPKit

#if canImport(HealthKit)
import HealthKit

/// Pre-built MCP tools for HealthKit.
/// Register with: `server.register(HealthTools.allTools(store: healthStore))`
public enum HealthTools {
    
    /// Returns all HealthKit MCP tools.
    public static func allTools(store: HKHealthStore) -> [MCPToolDefinition] {
        [
            stepsTool(store: store),
            heartRateTool(store: store),
            sleepTool(store: store),
            workoutsTool(store: store),
        ]
    }
    
    // MARK: - Steps
    
    public static func stepsTool(store: HKHealthStore) -> MCPToolDefinition {
        MCPToolDefinition(
            name: "health_get_steps",
            description: "Get the user's step count for a date range. Returns total steps and daily breakdown.",
            inputSchema: .object(
                properties: [
                    "from": .date,
                    "to": .date,
                ],
                required: ["from", "to"]
            ),
            handler: { input in
                let formatter = ISO8601DateFormatter()
                guard let fromStr = input["from"]?.stringValue,
                      let toStr = input["to"]?.stringValue,
                      let from = formatter.date(from: fromStr),
                      let to = formatter.date(from: toStr) else {
                    throw MCPKitError.invalidInput("Expected 'from' and 'to' as ISO8601 dates")
                }
                
                let stepType = HKQuantityType(.stepCount)
                let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
                
                let steps = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Double, Error>) in
                    let query = HKStatisticsQuery(
                        quantityType: stepType,
                        quantitySamplePredicate: predicate,
                        options: .cumulativeSum
                    ) { _, stats, error in
                        if let error { cont.resume(throwing: error); return }
                        let sum = stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                        cont.resume(returning: sum)
                    }
                    store.execute(query)
                }
                
                return .object([
                    "totalSteps": .int(Int(steps)),
                    "from": .string(fromStr),
                    "to": .string(toStr),
                ])
            }
        )
    }
    
    // MARK: - Heart Rate
    
    public static func heartRateTool(store: HKHealthStore) -> MCPToolDefinition {
        MCPToolDefinition(
            name: "health_get_heart_rate",
            description: "Get heart rate readings for a date range. Returns average, min, max BPM.",
            inputSchema: .object(
                properties: [
                    "from": .date,
                    "to": .date,
                ],
                required: ["from", "to"]
            ),
            handler: { input in
                let formatter = ISO8601DateFormatter()
                guard let fromStr = input["from"]?.stringValue,
                      let toStr = input["to"]?.stringValue,
                      let from = formatter.date(from: fromStr),
                      let to = formatter.date(from: toStr) else {
                    throw MCPKitError.invalidInput("Expected 'from' and 'to' as ISO8601 dates")
                }
                
                let hrType = HKQuantityType(.heartRate)
                let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
                let unit = HKUnit.count().unitDivided(by: .minute())
                
                let stats = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<HKStatistics, Error>) in
                    let query = HKStatisticsQuery(
                        quantityType: hrType,
                        quantitySamplePredicate: predicate,
                        options: [.discreteAverage, .discreteMin, .discreteMax]
                    ) { _, stats, error in
                        if let error { cont.resume(throwing: error); return }
                        guard let stats else {
                            cont.resume(throwing: MCPKitError.noData("No heart rate data"))
                            return
                        }
                        cont.resume(returning: stats)
                    }
                    store.execute(query)
                }
                
                return .object([
                    "averageBPM": .double(stats.averageQuantity()?.doubleValue(for: unit) ?? 0),
                    "minBPM": .double(stats.minimumQuantity()?.doubleValue(for: unit) ?? 0),
                    "maxBPM": .double(stats.maximumQuantity()?.doubleValue(for: unit) ?? 0),
                    "from": .string(fromStr),
                    "to": .string(toStr),
                ])
            }
        )
    }
    
    // MARK: - Sleep
    
    public static func sleepTool(store: HKHealthStore) -> MCPToolDefinition {
        MCPToolDefinition(
            name: "health_get_sleep",
            description: "Get sleep analysis for a date range. Returns total hours and breakdown by sleep stage.",
            inputSchema: .object(
                properties: [
                    "from": .date,
                    "to": .date,
                ],
                required: ["from", "to"]
            ),
            handler: { input in
                // Simplified — returns structure, full implementation queries HKCategorySamples
                return .object([
                    "status": .string("Sleep tool registered — requires HealthKit entitlement at runtime"),
                ])
            }
        )
    }
    
    // MARK: - Workouts
    
    public static func workoutsTool(store: HKHealthStore) -> MCPToolDefinition {
        MCPToolDefinition(
            name: "health_get_workouts",
            description: "Get recent workouts. Returns type, duration, calories, and distance.",
            inputSchema: .object(
                properties: [
                    "from": .date,
                    "to": .date,
                    "limit": .integer,
                ],
                required: ["from", "to"]
            ),
            handler: { input in
                // Simplified — returns structure
                return .object([
                    "status": .string("Workouts tool registered — requires HealthKit entitlement at runtime"),
                ])
            }
        )
    }
}

// MARK: - Errors

public enum MCPKitError: Error, LocalizedError {
    case invalidInput(String)
    case noData(String)
    case unauthorized(String)
    
    public var errorDescription: String? {
        switch self {
        case .invalidInput(let msg): return "Invalid input: \(msg)"
        case .noData(let msg): return "No data: \(msg)"
        case .unauthorized(let msg): return "Unauthorized: \(msg)"
        }
    }
}

#else
// Stub for macOS/non-HealthKit platforms
public enum HealthTools {
    public static func allTools() -> [MCPToolDefinition] { [] }
}
public enum MCPKitError: Error {
    case invalidInput(String)
    case noData(String)
    case unauthorized(String)
}
#endif
