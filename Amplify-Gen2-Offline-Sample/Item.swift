//
//  Item.swift
//  Amplify-Gen2-Offline-Sample
//
//  Created by Mukherjee, Subhayu on 01/10/25.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
