//
//  Amplify_Gen2_Offline_SampleApp.swift
//  Amplify-Gen2-Offline-Sample
//
//  Created by Mukherjee, Subhayu on 01/10/25.
//

import SwiftUI
import Amplify
import AWSAPIPlugin

@main
struct Amplify_Gen2_Offline_SampleApp: App {
    
    init() {
        
         configureAmplify()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
    
    private func configureAmplify() {
        let awsApiPlugin = AWSAPIPlugin(modelRegistration: AmplifyModels())
                do {
                    try Amplify.add(plugin: awsApiPlugin)
                    try Amplify.configure(with: .amplifyOutputs)
                    print("Initialized Amplify");
                } catch {
            print("Failed to configure Amplify: \(error)")
        }
    }
}
