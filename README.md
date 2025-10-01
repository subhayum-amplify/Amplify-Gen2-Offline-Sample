# iOS Offline-First Todo App with AWS Amplify Gen2

A production-ready iOS Todo application demonstrating offline-first architecture with local queues and AWS Amplify Gen2 backend integration.

## 🌟 Features

- ✅ **Offline-First Architecture**: Full functionality without internet connection
- 🔄 **Automatic Sync**: Queue-based synchronization when online
- 📱 **Native iOS App**: Built with SwiftUI and modern iOS frameworks
- ☁️ **AWS Amplify Gen2**: Serverless backend with GraphQL API
- 🔒 **Secure**: Guest authentication with AWS Cognito
- 📊 **Real-time Status**: Visual sync indicators and network status
- 🚀 **Production Ready**: Comprehensive error handling and retry mechanisms

## 📱 Screenshots

### Main Interface
- Todo list with completion toggles
- Real-time sync status indicators (Local/Synced)
- Network connectivity status
- Pending operations counter

### Key Functionality
- Create todos offline/online
- Update completion status with immediate UI feedback
- Delete todos with swipe gesture or individual buttons
- Automatic background sync when network becomes available
- Manual sync controls and cloud data loading

## 🏗️ Architecture

This app implements a sophisticated offline-first architecture:

### Client-Side (iOS)
- **SwiftUI**: Declarative UI with reactive updates
- **TodoService**: Core business logic with queue management
- **Local Storage**: UserDefaults for persistence
- **Network Monitoring**: Real-time connectivity detection
- **Queue System**: Reliable operation queuing for offline scenarios

### Server-Side (AWS)
- **AWS Amplify Gen2**: Infrastructure as code
- **Amazon AppSync**: GraphQL API with real-time capabilities
- **Amazon DynamoDB**: NoSQL database with auto-scaling
- **Amazon Cognito**: Identity and access management
- **AWS CloudFormation**: Automated resource provisioning

## 🚀 Quick Start

### Prerequisites
- Xcode 15.0+ with iOS 17.0+ deployment target
- Node.js 18+ and npm
- AWS CLI configured with appropriate permissions
- Git for version control

### 1. Clone the Repository
```bash
git clone https://github.com/yourusername/ios-offline-todo-amplify.git
cd ios-offline-todo-amplify
```

### 2. Deploy AWS Backend
```bash
# Install dependencies
npm install

# Deploy to AWS (keep terminal open)
npx ampx sandbox
```

### 3. Setup iOS Project
1. Open `Amplify-Gen2-Offline-Sample.xcodeproj` in Xcode
2. Add Amplify Swift SDK via Package Manager:
   - URL: `https://github.com/aws-amplify/amplify-swift`
   - Products: `Amplify`, `AWSAPIPlugin`
3. Ensure `amplify_outputs.json` is added to the project
4. Build and run the app

## 📚 Documentation

- **[Setup Guide](SETUP.md)**: Complete step-by-step setup instructions
- **[Architecture](ARCHITECTURE.md)**: Detailed technical architecture and data flow
- **[API Documentation](amplify/data/resource.ts)**: GraphQL schema and data model

## 🔧 Key Components

### TodoService
The core service managing offline operations and cloud synchronization:
- Local CRUD operations with immediate UI updates
- Queue-based operation management for offline scenarios
- Automatic sync when network becomes available
- Conflict resolution and error handling

### Data Models
- **LocalTodo**: Client-side model with sync status tracking
- **QueuedOperation**: Operation queue items for offline sync
- **Todo (Generated)**: Amplify-generated model for cloud operations

### Sync Mechanism
1. **Local-First**: All operations work locally first
2. **Queue Operations**: Changes queued for cloud sync
3. **Auto-Sync**: Automatic synchronization when online
4. **Status Tracking**: Real-time sync status indicators
5. **Error Recovery**: Robust retry mechanisms

## 🛠️ Development

### Project Structure
```
├── Amplify-Gen2-Offline-Sample/     # iOS App
│   ├── AmplifyModels/               # Generated Amplify models
│   ├── TodoService.swift            # Core business logic
│   ├── ContentView.swift            # Main UI
│   └── App.swift                    # App configuration
├── amplify/                         # Backend configuration
│   ├── data/resource.ts             # GraphQL schema
│   └── backend.ts                   # Backend setup
├── amplify_outputs.json             # Generated config
├── SETUP.md                         # Setup instructions
├── ARCHITECTURE.md                  # Technical documentation
└── README.md                        # This file
```

### Local Development
```bash
# Start backend in sandbox mode
npx ampx sandbox

# Open iOS project in Xcode
open Amplify-Gen2-Offline-Sample.xcodeproj

# Build and run the app
# Use iOS Simulator or physical device
```

### Testing Offline Functionality
1. **Create todos while offline**: Turn off WiFi/cellular, add todos
2. **Verify local storage**: Todos appear with "Local" status
3. **Test sync**: Turn on connectivity, watch sync status change
4. **Verify cloud data**: Check AWS console for synced data

## 🔍 Key Features Demo

### Offline Capabilities
- Create, update, and delete todos without internet
- All changes stored locally with UserDefaults
- Queue operations for later synchronization
- Full app functionality in airplane mode

### Online Synchronization
- Automatic sync when network becomes available
- Real-time status indicators (Local/Synced)
- Individual and bulk sync operations
- Cloud data loading and merging

### User Experience
- Immediate UI feedback for all operations
- Visual network status indicators
- Pending operations counter
- Smooth transitions between offline/online states

## 🧪 Testing

### Manual Testing Scenarios
1. **Offline Creation**: Create todos without internet connection
2. **Network Transitions**: Test app behavior during connectivity changes
3. **Sync Verification**: Confirm data appears in AWS console
4. **Error Handling**: Test with poor network conditions
5. **Data Persistence**: Verify data survives app restarts

### Debug Features
- Console logging for all sync operations
- Debug menu with sync status verification
- Cloud status verification tools
- Operation queue inspection

## 🚀 Deployment

### iOS App Store
1. Configure signing and provisioning profiles
2. Update bundle identifier and version
3. Build for release configuration
4. Submit via Xcode or App Store Connect

### AWS Production
1. Deploy to production environment:
   ```bash
   npx ampx pipeline deploy --branch main
   ```
2. Update iOS app with production `amplify_outputs.json`
3. Configure custom domain (optional)
4. Set up monitoring and alerts

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

### Development Guidelines
- Follow Swift coding conventions
- Add comprehensive comments for complex logic
- Update documentation for new features
- Test offline functionality thoroughly
- Ensure backward compatibility



## 🙏 Acknowledgments

- **AWS Amplify Team**: For the excellent Gen2 framework
- **Apple**: For SwiftUI and iOS development tools
- **Community**: For feedback and contributions

## 📞 Support

- **Issues**: [GitHub Issues](https://github.com/yourusername/ios-offline-todo-amplify/issues)
- **Discussions**: [GitHub Discussions](https://github.com/yourusername/ios-offline-todo-amplify/discussions)
- **Documentation**: [Setup Guide](SETUP.md) | [Architecture](ARCHITECTURE.md)

## 🔗 Related Projects

- [AWS Amplify Documentation](https://docs.amplify.aws/gen2/)
- [SwiftUI Documentation](https://developer.apple.com/xcode/swiftui/)
- [iOS App Development](https://developer.apple.com/ios/)

---

**Built with ❤️ using AWS Amplify Gen2 and SwiftUI**