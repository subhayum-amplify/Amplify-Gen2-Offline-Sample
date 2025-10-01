// swiftlint:disable all
import Amplify
import Foundation

public struct Todo: Model {
  public let id: String
  public var content: String
  public var isDone: Bool?
  public var timestamp: Temporal.DateTime
  public var isUploadedToCloud: Bool?
  public var lastSyncAttempt: Temporal.DateTime?
  public var createdAt: Temporal.DateTime?
  public var updatedAt: Temporal.DateTime?
  
  public init(id: String = UUID().uuidString,
      content: String,
      isDone: Bool? = nil,
      timestamp: Temporal.DateTime,
      isUploadedToCloud: Bool? = nil,
      lastSyncAttempt: Temporal.DateTime? = nil) {
    self.init(id: id,
      content: content,
      isDone: isDone,
      timestamp: timestamp,
      isUploadedToCloud: isUploadedToCloud,
      lastSyncAttempt: lastSyncAttempt,
      createdAt: nil,
      updatedAt: nil)
  }
  internal init(id: String = UUID().uuidString,
      content: String,
      isDone: Bool? = nil,
      timestamp: Temporal.DateTime,
      isUploadedToCloud: Bool? = nil,
      lastSyncAttempt: Temporal.DateTime? = nil,
      createdAt: Temporal.DateTime? = nil,
      updatedAt: Temporal.DateTime? = nil) {
      self.id = id
      self.content = content
      self.isDone = isDone
      self.timestamp = timestamp
      self.isUploadedToCloud = isUploadedToCloud
      self.lastSyncAttempt = lastSyncAttempt
      self.createdAt = createdAt
      self.updatedAt = updatedAt
  }
}