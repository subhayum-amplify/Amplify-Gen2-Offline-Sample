//
//  TodoService.swift
//  Amplify-Gen2-Offline-Sample
//
//  Created by Mukherjee, Subhayu on 01/10/25.
//

import Foundation

import Amplify
import Network

// Local queue item for offline operations
struct QueuedOperation: Codable, Identifiable {
    let id: UUID
    let type: OperationType
    let todoId: String?
    let content: String?
    let isDone: Bool?
    let timestamp: Date
    
    init(type: OperationType, todoId: String?, content: String? = nil, isDone: Bool? = nil, timestamp: Date = Date()) {
        self.id = UUID()
        self.type = type
        self.todoId = todoId
        self.content = content
        self.isDone = isDone
        self.timestamp = timestamp
    }
    
    enum OperationType: String, Codable {
        case create, update, delete
    }
}

// Local Todo model for offline storage
struct LocalTodo: Codable, Identifiable {
    var id: String  // Changed to var so we can update it with cloud ID
    var content: String
    var isDone: Bool
    var timestamp: Date
    var isUploadedToCloud: Bool
    var lastSyncAttempt: Date?
    var cloudId: String?  // Track the cloud ID separately
    
    init(content: String, isDone: Bool = false) {
        self.id = UUID().uuidString
        self.content = content
        self.isDone = isDone
        self.timestamp = Date()
        self.isUploadedToCloud = false
        self.lastSyncAttempt = nil
        self.cloudId = nil
    }
    
    // Initializer for creating from cloud Todo data
    init(id: String, content: String, isDone: Bool, timestamp: Date, isUploadedToCloud: Bool, lastSyncAttempt: Date? = nil) {
        self.id = id
        self.content = content
        self.isDone = isDone
        self.timestamp = timestamp
        self.isUploadedToCloud = isUploadedToCloud
        self.lastSyncAttempt = lastSyncAttempt
        self.cloudId = id  // Cloud todos have same ID for local and cloud
    }
}

@MainActor
class TodoService: ObservableObject {
    @Published var todos: [LocalTodo] = []
    @Published var isOnline: Bool = false
    @Published var pendingOperations: Int = 0
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")
    private let userDefaults = UserDefaults.standard
    
    private let todosKey = "local_todos"
    private let queueKey = "operation_queue"
    
    init() {
        loadLocalTodos()
        startNetworkMonitoring()
        loadPendingOperations()
    }
    
    // MARK: - Local Storage Operations
    
    func loadLocalTodos() {
        if let data = userDefaults.data(forKey: todosKey),
           let todos = try? JSONDecoder().decode([LocalTodo].self, from: data) {
            self.todos = todos.sorted { $0.timestamp > $1.timestamp }
        }
    }
    
    private func saveLocalTodos() {
        if let data = try? JSONEncoder().encode(todos) {
            userDefaults.set(data, forKey: todosKey)
        }
    }
    
    func createTodo(content: String, isDone: Bool = false) {
        let newTodo = LocalTodo(content: content, isDone: isDone)
        todos.append(newTodo)
        todos.sort { $0.timestamp > $1.timestamp }
        saveLocalTodos()
        
        // Queue for cloud sync
        queueOperation(.create, todoId: newTodo.id, content: content, isDone: isDone)
        
        if isOnline {
            syncPendingOperations()
        }
    }
    
    func updateTodo(_ todo: LocalTodo, isDone: Bool? = nil) {
        guard let index = todos.firstIndex(where: { $0.id == todo.id }) else { 
            print("❌ Error: Todo not found for update: \(todo.id)")
            return 
        }
        
        print("🔄 Updating local todo: \(todo.content)")
        print("   Before - isDone: \(todos[index].isDone), isUploadedToCloud: \(todos[index].isUploadedToCloud)")
        
        if let isDone = isDone {
            todos[index].isDone = isDone
            print("   ✅ Updated isDone to: \(isDone)")
        }
        
        // Mark as needing sync
        todos[index].isUploadedToCloud = false
        todos[index].lastSyncAttempt = nil
        
        print("   📝 After local update - isDone: \(todos[index].isDone), isUploadedToCloud: \(todos[index].isUploadedToCloud)")
        
        saveLocalTodos()
        
        // Force UI update by triggering objectWillChange
        objectWillChange.send()
        
        // Queue for cloud sync
        queueOperation(.update, todoId: todo.id, content: todos[index].content, isDone: todos[index].isDone)
        
        print("   📤 Queued for sync - Pending operations: \(getOperationQueue().count)")
        
        if isOnline {
            print("   🌐 Online - Starting sync...")
            syncPendingOperations()
        } else {
            print("   📴 Offline - Will sync when online")
        }
    }
    
    func deleteTodo(_ todo: LocalTodo) {
        todos.removeAll { $0.id == todo.id }
        saveLocalTodos()
        
        // Queue for cloud sync
        queueOperation(.delete, todoId: todo.id)
        
        if isOnline {
            syncPendingOperations()
        }
    }
    
    // MARK: - Queue Operations
    
    private func queueOperation(_ type: QueuedOperation.OperationType, todoId: String, content: String? = nil, isDone: Bool? = nil) {
        let operation = QueuedOperation(
            type: type,
            todoId: todoId,
            content: content,
            isDone: isDone,
            timestamp: Date()
        )
        
        var queue = getOperationQueue()
        queue.append(operation)
        saveOperationQueue(queue)
        updatePendingCount()
    }
    
    private func getOperationQueue() -> [QueuedOperation] {
        if let data = userDefaults.data(forKey: queueKey),
           let queue = try? JSONDecoder().decode([QueuedOperation].self, from: data) {
            return queue
        }
        return []
    }
    
    private func saveOperationQueue(_ queue: [QueuedOperation]) {
        if let data = try? JSONEncoder().encode(queue) {
            userDefaults.set(data, forKey: queueKey)
        }
    }
    
    private func loadPendingOperations() {
        updatePendingCount()
    }
    
    private func updatePendingCount() {
        pendingOperations = getOperationQueue().count
    }
    
    // MARK: - Cloud Sync Operations
    
    func syncPendingOperations() {
        guard isOnline else {
            print("Cannot sync: offline")
            return
        }
        
        let queue = getOperationQueue()
        guard !queue.isEmpty else {
            print("No pending operations to sync")
            return
        }
        
        print("Syncing \(queue.count) pending operations...")
        
        Task {
            var successfulOperations: [QueuedOperation] = []
            var failedOperations: [QueuedOperation] = []
            
            for operation in queue {
                do {
                    try await syncOperation(operation)
                    successfulOperations.append(operation)
                } catch {
                    print("Operation failed, will retry later: \(operation.type) - \(error)")
                    failedOperations.append(operation)
                }
            }
            
            await MainActor.run {
                // Only remove successful operations from queue
                self.saveOperationQueue(failedOperations)
                self.updatePendingCount()
                
                // Mark corresponding local todos as synced for successful operations
                self.markSyncedOperations(successfulOperations)
                
                print("Sync completed: \(successfulOperations.count) successful, \(failedOperations.count) failed")
            }
        }
    }
    
    private func markSyncedOperations(_ operations: [QueuedOperation]) {
        // Sync status is now handled directly in syncOperation function
        // This function is kept for any additional post-sync processing if needed
        print("📊 Sync summary: \(operations.count) operations completed")
    }
    
    private func syncOperation(_ operation: QueuedOperation) async throws {
        switch operation.type {
        case .create:
            if let content = operation.content, let isDone = operation.isDone, let localId = operation.todoId {
                let todo = Todo(
                    content: content,
                    isDone: isDone,
                    timestamp: Temporal.DateTime(operation.timestamp),
                    isUploadedToCloud: true  // Set to true since we're creating it in the cloud
                )
                
                let result = try await Amplify.API.mutate(request: .create(todo))
                switch result {
                case .success(let createdTodo):
                    print("✅ Created todo in cloud: \(createdTodo.content) with ID: \(createdTodo.id)")
                    
                    // Update local todo with cloud ID
                    await MainActor.run {
                        if let index = self.todos.firstIndex(where: { $0.id == localId }) {
                            print("   🔄 Updating local todo with cloud data...")
                            print("   Before - cloudId: \(self.todos[index].cloudId ?? "nil"), isUploadedToCloud: \(self.todos[index].isUploadedToCloud)")
                            
                            self.todos[index].cloudId = createdTodo.id
                            self.todos[index].isUploadedToCloud = true
                            self.todos[index].lastSyncAttempt = Date()
                            self.saveLocalTodos()
                            
                            // Force UI update
                            self.objectWillChange.send()
                            
                            print("   ✅ After - cloudId: \(createdTodo.id), isUploadedToCloud: \(self.todos[index].isUploadedToCloud)")
                            print("   ✅ Todo '\(self.todos[index].content)' created and synced to cloud")
                        } else {
                            print("   ❌ Could not find local todo to update with cloud ID: \(localId)")
                        }
                    }
                    
                case .failure(let error):
                    print("❌ Failed to create todo: \(error)")
                    throw error
                }
            }
            
        case .update:
            if let localId = operation.todoId,
               let content = operation.content,
               let isDone = operation.isDone {
                
                // Find the cloud ID for this local todo
                let localTodo = todos.first { $0.id == localId }
                let cloudId = localTodo?.cloudId ?? localId
                
                print("🔄 Updating todo - Local ID: \(localId), Cloud ID: \(cloudId)")
                
                // Fetch the existing todo from cloud using cloud ID
                let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                switch queryResult {
                case .success(let existingTodo):
                    if let existingTodo = existingTodo {
                        // Update the existing todo with new values
                        var updatedTodo = existingTodo
                        updatedTodo.content = content
                        updatedTodo.isDone = isDone
                        updatedTodo.isUploadedToCloud = true  // Set to true since we're successfully syncing to cloud
                        
                        let updateResult = try await Amplify.API.mutate(request: .update(updatedTodo))
                        switch updateResult {
                        case .success(let updated):
                            print("✅ Updated todo in cloud: \(updated.content)")
                            print("   isDone: \(updated.isDone ?? false)")
                            print("   isUploadedToCloud: \(updated.isUploadedToCloud ?? false)")
                            
                            // Mark local todo as synced
                            await MainActor.run {
                                if let index = self.todos.firstIndex(where: { $0.id == localId }) {
                                    print("   🔄 Marking todo as synced...")
                                    print("   Before sync mark - isUploadedToCloud: \(self.todos[index].isUploadedToCloud)")
                                    
                                    self.todos[index].isUploadedToCloud = true
                                    self.todos[index].lastSyncAttempt = Date()
                                    self.saveLocalTodos()
                                    
                                    // Force UI update
                                    self.objectWillChange.send()
                                    
                                    print("   ✅ After sync mark - isUploadedToCloud: \(self.todos[index].isUploadedToCloud)")
                                    print("   ✅ Todo '\(self.todos[index].content)' marked as synced to cloud")
                                } else {
                                    print("   ❌ Could not find local todo to mark as synced: \(localId)")
                                }
                            }
                            
                        case .failure(let error):
                            print("❌ Failed to update todo: \(error)")
                            throw error
                        }
                    } else {
                        print("❌ Todo not found in cloud for update: \(cloudId)")
                        throw NSError(domain: "TodoService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Todo not found in cloud"])
                    }
                case .failure(let error):
                    print("❌ Failed to fetch todo for update: \(error)")
                    throw error
                }
            }
            
        case .delete:
            if let localId = operation.todoId {
                // Find the cloud ID for this local todo
                let localTodo = todos.first { $0.id == localId }
                let cloudId = localTodo?.cloudId ?? localId
                
                print("🗑️ Deleting todo - Local ID: \(localId), Cloud ID: \(cloudId)")
                
                // Fetch the existing todo from cloud using cloud ID
                let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                switch queryResult {
                case .success(let existingTodo):
                    if let existingTodo = existingTodo {
                        let deleteResult = try await Amplify.API.mutate(request: .delete(existingTodo))
                        switch deleteResult {
                        case .success(let deletedTodo):
                            print("✅ Deleted todo from cloud: \(deletedTodo.id)")
                        case .failure(let error):
                            print("❌ Failed to delete todo: \(error)")
                            throw error
                        }
                    } else {
                        print("⚠️ Todo not found in cloud for deletion (may already be deleted): \(cloudId)")
                        // Don't throw error for already deleted todos
                    }
                case .failure(let error):
                    print("❌ Failed to fetch todo for deletion: \(error)")
                    throw error
                }
            }
        }
    }
    

    
    func loadFromCloud() {
        guard isOnline else {
            print("Cannot load from cloud: offline")
            return
        }
        
        Task {
            do {
                let result = try await Amplify.API.query(request: .list(Todo.self))
                let cloudTodos = try result.get()
                
                await MainActor.run {
                    // Merge cloud todos with existing local todos
                    var mergedTodos: [LocalTodo] = []
                    
                    for cloudTodo in cloudTodos {
                        // Check if we already have this todo locally (by cloud ID)
                        if let existingIndex = self.todos.firstIndex(where: { $0.cloudId == cloudTodo.id }) {
                            // Update existing local todo with cloud data
                            var existingTodo = self.todos[existingIndex]
                            existingTodo.content = cloudTodo.content
                            existingTodo.isDone = cloudTodo.isDone ?? false
                            existingTodo.timestamp = cloudTodo.timestamp.foundationDate
                            existingTodo.isUploadedToCloud = true
                            existingTodo.lastSyncAttempt = Date()
                            mergedTodos.append(existingTodo)
                        } else {
                            // Create new local todo from cloud data
                            let localTodo = LocalTodo(
                                id: cloudTodo.id,
                                content: cloudTodo.content,
                                isDone: cloudTodo.isDone ?? false,
                                timestamp: cloudTodo.timestamp.foundationDate,
                                isUploadedToCloud: true,
                                lastSyncAttempt: Date()
                            )
                            mergedTodos.append(localTodo)
                        }
                    }
                    
                    // Add any local-only todos that haven't been synced yet
                    for localTodo in self.todos {
                        if localTodo.cloudId == nil && !localTodo.isUploadedToCloud {
                            mergedTodos.append(localTodo)
                        }
                    }
                    
                    self.todos = mergedTodos.sorted { $0.timestamp > $1.timestamp }
                    self.saveLocalTodos()
                }
                
                print("Loaded \(cloudTodos.count) todos from cloud")
            } catch {
                print("Failed to load from cloud: \(error)")
            }
        }
    }
    
    // MARK: - Network Monitoring
    
    private func startNetworkMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOnline = path.status == .satisfied
                print("Network status: \(path.status == .satisfied ? "Online" : "Offline")")
                
                if path.status == .satisfied {
                    // Auto-sync when coming online
                    self?.syncPendingOperations()
                }
            }
        }
        monitor.start(queue: queue)
    }
    
    func clearAllData() {
        // Clear local data immediately
        todos.removeAll()
        saveLocalTodos()
        saveOperationQueue([])
        updatePendingCount()
        
        print("✅ Cleared all local data")
    }
    
    func clearAllDataIncludingCloud() {
        guard isOnline else {
            print("❌ Cannot clear cloud data: offline")
            return
        }
        
        print("🗑️ Clearing all data from local and cloud...")
        
        Task {
            do {
                // First, get all todos from cloud
                let result = try await Amplify.API.query(request: .list(Todo.self))
                let cloudTodos = try result.get()
                
                print("📋 Found \(cloudTodos.count) todos in cloud to delete")
                
                // Delete each todo from cloud
                for cloudTodo in cloudTodos {
                    do {
                        let deleteResult = try await Amplify.API.mutate(request: .delete(cloudTodo))
                        switch deleteResult {
                        case .success(let deletedTodo):
                            print("✅ Deleted from cloud: \(deletedTodo.content)")
                        case .failure(let error):
                            print("❌ Failed to delete from cloud: \(cloudTodo.content) - \(error)")
                        }
                    } catch {
                        print("❌ Error deleting from cloud: \(cloudTodo.content) - \(error)")
                    }
                }
                
                // Clear local data
                await MainActor.run {
                    self.todos.removeAll()
                    self.saveLocalTodos()
                    self.saveOperationQueue([])
                    self.updatePendingCount()
                    self.objectWillChange.send()
                    
                    print("✅ Cleared all local and cloud data")
                }
                
            } catch {
                print("❌ Failed to clear cloud data: \(error)")
                
                // Still clear local data even if cloud fails
                await MainActor.run {
                    self.todos.removeAll()
                    self.saveLocalTodos()
                    self.saveOperationQueue([])
                    self.updatePendingCount()
                    self.objectWillChange.send()
                    
                    print("✅ Cleared local data (cloud clear failed)")
                }
            }
        }
    }
    
    func deleteFromCloud(_ todo: LocalTodo) {
        guard isOnline else {
            print("❌ Cannot delete from cloud: offline")
            return
        }
        
        guard let cloudId = todo.cloudId else {
            print("❌ Cannot delete from cloud: no cloud ID")
            return
        }
        
        print("🗑️ Deleting '\(todo.content)' from cloud...")
        
        Task {
            do {
                // First fetch the todo from cloud
                let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                switch queryResult {
                case .success(let existingTodo):
                    if let existingTodo = existingTodo {
                        let deleteResult = try await Amplify.API.mutate(request: .delete(existingTodo))
                        switch deleteResult {
                        case .success(let deletedTodo):
                            print("✅ Deleted '\(deletedTodo.content)' from cloud")
                            
                            // Remove from local array
                            await MainActor.run {
                                self.todos.removeAll { $0.id == todo.id }
                                self.saveLocalTodos()
                                self.objectWillChange.send()
                                print("✅ Removed '\(todo.content)' from local storage")
                            }
                            
                        case .failure(let error):
                            print("❌ Failed to delete from cloud: \(error)")
                        }
                    } else {
                        print("⚠️ Todo not found in cloud (may already be deleted)")
                        
                        // Remove from local anyway
                        await MainActor.run {
                            self.todos.removeAll { $0.id == todo.id }
                            self.saveLocalTodos()
                            self.objectWillChange.send()
                            print("✅ Removed '\(todo.content)' from local storage")
                        }
                    }
                case .failure(let error):
                    print("❌ Failed to fetch todo for deletion: \(error)")
                }
            } catch {
                print("❌ Error deleting from cloud: \(error)")
            }
        }
    }
    
    // Debug function to check sync status
    func debugSyncStatus() {
        print("📊 Current Sync Status:")
        for (index, todo) in todos.enumerated() {
            print("   \(index + 1). '\(todo.content)'")
            print("      ID: \(todo.id)")
            print("      Cloud ID: \(todo.cloudId ?? "nil")")
            print("      isDone: \(todo.isDone)")
            print("      isUploadedToCloud: \(todo.isUploadedToCloud)")
            print("      lastSyncAttempt: \(todo.lastSyncAttempt?.description ?? "nil")")
            print("      ---")
        }
        print("   Pending operations: \(pendingOperations)")
        print("   Online status: \(isOnline)")
    }
    
    // Function to verify cloud sync status and fix discrepancies
    func verifyCloudSyncStatus() {
        guard isOnline else {
            print("❌ Cannot verify cloud status: offline")
            return
        }
        
        Task {
            print("🔍 Verifying cloud sync status...")
            
            for todo in todos {
                if let cloudId = todo.cloudId {
                    do {
                        let queryResult = try await Amplify.API.query(request: .get(Todo.self, byId: cloudId))
                        switch queryResult {
                        case .success(let cloudTodo):
                            if let cloudTodo = cloudTodo {
                                let cloudSyncStatus = cloudTodo.isUploadedToCloud ?? false
                                let localSyncStatus = todo.isUploadedToCloud
                                
                                print("   📋 '\(todo.content)':")
                                print("      Local isUploadedToCloud: \(localSyncStatus)")
                                print("      Cloud isUploadedToCloud: \(cloudSyncStatus)")
                                
                                if localSyncStatus != cloudSyncStatus {
                                    print("      ⚠️ MISMATCH DETECTED!")
                                    
                                    // Update local to match cloud reality
                                    await MainActor.run {
                                        if let index = self.todos.firstIndex(where: { $0.id == todo.id }) {
                                            self.todos[index].isUploadedToCloud = cloudSyncStatus
                                            self.saveLocalTodos()
                                            self.objectWillChange.send()
                                            print("      ✅ Fixed local status to match cloud: \(cloudSyncStatus)")
                                        }
                                    }
                                } else {
                                    print("      ✅ Status matches")
                                }
                            } else {
                                print("   ❌ Todo not found in cloud: \(cloudId)")
                            }
                        case .failure(let error):
                            print("   ❌ Failed to query cloud todo: \(error)")
                        }
                    } catch {
                        print("   ❌ Error verifying cloud status: \(error)")
                    }
                } else {
                    print("   📝 '\(todo.content)': No cloud ID (local only)")
                }
            }
            
            print("🔍 Cloud verification complete")
        }
    }
}
