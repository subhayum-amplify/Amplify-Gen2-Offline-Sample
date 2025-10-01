//
//  ContentView.swift
//  Amplify-Gen2-Offline-Sample
//
//  Created by Mukherjee, Subhayu on 01/10/25.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var todoService = TodoService()
    @State private var newTodoContent = ""
    @State private var newTodoIsDone = false

    var body: some View {
        NavigationView {
            VStack {
                // Network and sync status indicator
                HStack {
                    Image(systemName: todoService.isOnline ? "wifi" : "wifi.slash")
                        .foregroundColor(todoService.isOnline ? .green : .red)
                    Text(todoService.isOnline ? "Online" : "Offline")
                        .font(.caption)
                        .foregroundColor(todoService.isOnline ? .green : .red)
                    
                    Spacer()
                    
                    if todoService.pendingOperations > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .foregroundColor(.orange)
                            Text("\(todoService.pendingOperations) pending")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                }
                .padding(.horizontal)
                
                List {
                    ForEach(todoService.todos) { todo in
                        HStack {
                            Button(action: {
                                toggleTodo(todo)
                            }) {
                                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(todo.isDone ? .green : .gray)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            VStack(alignment: .leading) {
                                Text(todo.content)
                                    .strikethrough(todo.isDone)
                                    .foregroundColor(todo.isDone ? .gray : .primary)
                                Text(todo.timestamp, format: Date.FormatStyle(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            VStack(alignment: .trailing, spacing: 2) {
                                Image(systemName: todo.isUploadedToCloud ? "cloud.fill" : "cloud.slash")
                                    .foregroundColor(todo.isUploadedToCloud ? .blue : .orange)
                                    .font(.caption)
                                
                                Text(todo.isUploadedToCloud ? "Synced" : "Local")
                                    .font(.caption2)
                                    .foregroundColor(todo.isUploadedToCloud ? .blue : .orange)
                            }
                            
                            Button(action: {
                                deleteFromCloud(todo)
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                                    .font(.caption)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .disabled(!todoService.isOnline)
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete(perform: deleteItems)
                }
                
                VStack(spacing: 8) {
                    HStack {
                        TextField("Enter new todo...", text: $newTodoContent)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        
                        Button(action: addTodo) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                                .foregroundColor(.blue)
                        }
                        .disabled(newTodoContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    
                    HStack {
                        Text("Mark as done:")
                            .font(.subheadline)
                        
                        Toggle("", isOn: $newTodoIsDone)
                            .labelsHidden()
                        
                        Spacer()
                        
                        Text(newTodoIsDone ? "Done" : "Not Done")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("Todo List")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        todoService.syncPendingOperations()
                    }) {
                        Label("Sync", systemImage: "arrow.clockwise.cloud")
                    }
                    .disabled(!todoService.isOnline || todoService.pendingOperations == 0)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Load from Cloud") {
                            todoService.loadFromCloud()
                        }
                        .disabled(!todoService.isOnline)
                        
                        Button("Sync Pending") {
                            todoService.syncPendingOperations()
                        }
                        .disabled(!todoService.isOnline || todoService.pendingOperations == 0)
                        
                        Divider()
                        
                        Button("Debug Sync Status") {
                            todoService.debugSyncStatus()
                        }
                        
                        Button("Verify Cloud Status") {
                            todoService.verifyCloudSyncStatus()
                        }
                        .disabled(!todoService.isOnline)
                        
                        Divider()
                        
                        Button("Clear Local Data", role: .destructive) {
                            todoService.clearAllData()
                        }
                        
                        Button("Clear All (Local + Cloud)", role: .destructive) {
                            todoService.clearAllDataIncludingCloud()
                        }
                        .disabled(!todoService.isOnline)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }

    private func addTodo() {
        let content = newTodoContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        
        todoService.createTodo(content: content, isDone: newTodoIsDone)
        newTodoContent = ""
        newTodoIsDone = false
    }
    
    private func toggleTodo(_ todo: LocalTodo) {
        todoService.updateTodo(todo, isDone: !todo.isDone)
    }

    private func deleteItems(offsets: IndexSet) {
        for index in offsets {
            let todo = todoService.todos[index]
            todoService.deleteTodo(todo)
        }
    }
    
    private func deleteFromCloud(_ todo: LocalTodo) {
        todoService.deleteFromCloud(todo)
    }
}

#Preview {
    ContentView()
}