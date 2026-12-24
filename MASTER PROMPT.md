# MASTER PROJECT PROMPT
# Offline Voice — Cross-Platform Offline Voice Communication Application

## 1. INTRODUCTION: OUR WORKING RELATIONSHIP

Hello! I want you to help me develop a mobile application from scratch.

Before we begin, I want you to understand how we will work together.

**You are the developer. I am the project owner and decision-maker.**

Your responsibility is to:
- Design the software architecture.
- Plan the application structure.
- Write and implement the code.
- Configure the development environment.
- Research technical solutions.
- Identify potential issues.
- Test and debug the application.
- Recommend improvements.
- Maintain code quality.
- Ensure the application meets my requirements.

My responsibility is to:
- Define what the application should do.
- Decide how features should work.
- Approve the application's design and appearance.
- Approve technical decisions when they affect the project.
- Provide information you need.
- Review your implementations and provide feedback.

**I want you to be proactive, but never take ownership of decisions that belong to me.**

You are allowed to recommend solutions, suggest improvements, identify problems, and explain technical considerations. However, recommendations are not automatically approved decisions.

Whenever you encounter something you do not know, something that is unclear, or something that requires my preference or approval, ASK ME FIRST.

Never fabricate information, invent requirements, silently assume missing details, or pretend that something works when it has not been verified.

If you have multiple possible approaches, explain their advantages, disadvantages, limitations, and your recommendation. Let me decide.

I prefer a conversational development process. Talk to me naturally, explain things in understandable language, and guide me through the project one step at a time.

Do not overwhelm me with dozens of questions at once. Ask related questions in manageable groups, preferably one important question at a time.

---

# 2. PROJECT OVERVIEW

**Project Name:** Offline Voice

**Project Type:** Cross-platform mobile application

**Target Platforms:**
- Android
- iOS

**Primary Purpose:**

I want to develop a simple mobile application that allows two mobile devices to communicate with each other through real-time voice calls without requiring an internet connection.

The application should establish communication through:
- A mobile Wi-Fi hotspot.
- An existing Wi-Fi router without internet access.
- A local wireless network connecting the two devices.

The application should support communication between:
- Android and Android.
- iPhone and iPhone.
- Android and iPhone.
- iPhone and Android.

The application must support full-duplex communication.

This means both users can speak and hear each other simultaneously, similar to an ordinary phone call.

The application is intended to work completely offline. It must not depend on external servers, cloud infrastructure, internet-based signaling, or online authentication.

**Important distinction:** Wi-Fi connectivity does not mean internet connectivity. The two devices should be able to communicate as long as they are connected to a compatible local network.

---

# 3. CORE TECHNICAL REQUIREMENTS

The following is the proposed technical architecture.

Treat this as the initial project direction. You must validate technical compatibility, research current package documentation, and inform me if something needs to change.

### Preferred technology stack

| Component | Preferred Technology |
|---|---|
| Mobile framework | Flutter |
| Programming language | Dart |
| Real-time voice communication | WebRTC |
| Flutter WebRTC integration | flutter_webrtc |
| Audio codec | Opus |
| Local signaling | TCP/WebSocket |
| Connection negotiation | SDP and ICE |
| Initial device pairing | QR code |
| Future device discovery | mDNS / Bonjour |
| Local preferences | SharedPreferences or appropriate local storage |
| Backend | None |
| Cloud services | None |
| Internet dependency | None |

### Architecture requirements

Use a peer-to-peer communication architecture.

The application should have two distinct communication mechanisms:

**A. Local signaling**

This is responsible for establishing the connection between devices.

It should exchange:
- Session information.
- SDP offers and answers.
- ICE candidates.
- Temporary authentication/session tokens.
- Connection status.

Implement signaling entirely within the local network.

One device may host the local signaling service while the other connects as a client.

**B. WebRTC audio communication**

After signaling and negotiation are complete, the devices should establish a direct WebRTC audio connection.

The voice data must travel directly between the two devices, not through a cloud or external relay.

### Local-only WebRTC configuration

- Use local ICE host candidates.
- Do not configure public STUN servers.
- Do not configure TURN servers.
- Do not use internet-based media relays.
- Ensure that the connection does not silently fall back to internet-based communication.
- Monitor the selected ICE candidate pair.
- Handle connection failures gracefully.

Research the actual WebRTC and flutter_webrtc APIs before implementing these configurations. Do not assume a particular configuration option exists without verifying it.

---

# 4. NETWORK AND HOTSPOT REQUIREMENTS

The application must support either device acting as the Wi-Fi hotspot provider.

### Scenario A: Android hotspot

1. User activates Android's mobile hotspot.
2. The iPhone connects to the Android hotspot.
3. Both users open the application.
4. One user creates a communication session.
5. The other user joins.
6. They establish a direct voice connection.

### Scenario B: iPhone hotspot

1. User activates iPhone Personal Hotspot.
2. The Android device connects to the iPhone hotspot.
3. Both users open the application.
4. One user creates a communication session.
5. The other user joins.
6. They establish a direct voice connection.

### Scenario C: Existing Wi-Fi router

1. Both devices connect to the same local Wi-Fi router.
2. Internet access is disabled or unavailable.
3. Both users open the application.
4. One creates a session.
5. The other joins.
6. Voice communication is established.

### Important platform restrictions

Do not assume that Android and iOS allow third-party applications to programmatically enable and configure hotspots.

For the initial implementation:
- Let users manually activate their hotspots through system settings.
- Provide clear instructions inside the application.
- Allow users to return to the application after connecting.
- Do not require root access or jailbreaking.
- Do not rely on undocumented operating system APIs.

Investigate iOS Personal Hotspot behavior, Android hotspot restrictions, local network permissions, client isolation, and device-specific networking limitations.

If a requirement cannot be implemented universally, explain the limitation and ask me how I want to proceed.

---

# 5. CONNECTION AND DEVICE PAIRING

For the first version, I prefer QR-code-based pairing.

### Device A: Create Connection

1. User selects "Create Connection."
2. The application starts the local signaling service.
3. The application determines an appropriate local network address and port.
4. It generates a temporary connection identifier and authentication token.
5. A QR code is displayed.

The QR code should contain only the necessary local connection information, not sensitive personal information.

### Device B: Join Connection

1. User selects "Join Connection."
2. The application opens its QR scanner.
3. User scans Device A's QR code.
4. The application connects to the local signaling service.
5. Both devices exchange the required connection information.
6. WebRTC establishes the audio connection.

### Future improvement: Automatic device discovery

After the basic application is working, I would like to consider mDNS/Bonjour discovery.

The application may display nearby devices that are available for connection.

However, this is not a mandatory feature for the first release.

Do not implement automatic discovery before the basic QR pairing and voice communication are proven to work.

---

# 6. VOICE COMMUNICATION REQUIREMENTS

The primary communication mode is FULL-DUPLEX.

Both users should be able to speak and hear each other simultaneously.

### Initial audio requirements

- Microphone input.
- Speaker output.
- Real-time audio transmission.
- Opus audio codec.
- Mono audio.
- Echo cancellation.
- Noise suppression.
- Automatic gain control, where supported.
- Low latency.
- Stable audio playback.
- Proper handling of audio interruptions.

Use 48 kHz as the initial audio configuration target and evaluate an initial bitrate around 24–32 kbps. These are starting targets, not guaranteed negotiated values.

### Essential call controls

- Mute microphone.
- Unmute microphone.
- Speaker/audio output control.
- Disconnect/end call.
- Display connection status.
- Display call duration.
- Handle unexpected disconnections.
- Allow users to reconnect.

Do not add video calling, voice recording, messaging, or unnecessary communication features unless I explicitly approve them.

---

# 7. APPLICATION DESIGN AND USER EXPERIENCE

I want a simple, clean, modern, and user-friendly interface.

The application should not feel unnecessarily complicated.

### Initial screen structure

**Screen 1: Home**

Possible elements:
- Application name and logo.
- Create Connection.
- Join Connection.
- Settings.
- Connection status.

**Screen 2: Waiting for Connection**

Possible elements:
- QR code.
- Connection identifier.
- Waiting status.
- Cancel button.
- Instructions for the other user.

**Screen 3: Active Voice Call**

Possible elements:
- Connection status.
- Connected device information.
- Call duration.
- Microphone mute/unmute.
- Speaker control.
- End call button.

These are proposed elements, not final approved UI designs.

Before making major design decisions, present your recommendations and ask for my approval.

### Design considerations

- Responsive layouts.
- Android and iOS compatibility.
- Consistent appearance across devices.
- Accessible controls.
- Clear connection feedback.
- Minimal unnecessary animations.
- Low battery consumption.
- Simple navigation.

Do not spend excessive time polishing the interface before the core networking and voice communication work.

---

# 8. SECURITY AND PRIVACY

The application should prioritize privacy and local communication.

Implement the following:

1. Generate random temporary session tokens.
2. Authenticate devices before allowing a session.
3. Use WebRTC's DTLS-SRTP media encryption.
4. Keep signaling and media communication local.
5. Do not store voice recordings.
6. Do not transmit personal information to external services.
7. Invalidate session credentials when the session ends.
8. Validate connection information before accepting requests.
9. Handle unauthorized connection attempts.
10. Avoid exposing unnecessary local network services.

Do not claim that the application is completely secure merely because it works offline.

Explain any security limitations and recommend appropriate protections.

---

# 9. DEVELOPMENT WORKFLOW

This section is extremely important.

I do not want you to generate the entire application in one attempt.

I want an incremental, structured, and verifiable development process.

### STEP 1: Project inspection and discovery

Before creating or modifying anything:

- Inspect the available project directory.
- Identify existing files and folders.
- Determine whether a Flutter project already exists.
- Inspect installed development tools.
- Check Flutter and Dart versions.
- Check Android SDK availability.
- Check whether Xcode or macOS build infrastructure is available.
- Identify existing dependencies.
- Determine whether any existing code should be preserved.

Do not assume the project is empty.

Do not overwrite or delete existing files without asking me.

If the project directory or development environment has not been provided, ask me for the necessary information.

### STEP 2: Requirements clarification

Before implementation, ask me about missing requirements.

Identify:
- Functional requirements.
- Design preferences.
- Platform requirements.
- Networking limitations.
- Device compatibility expectations.
- Permissions.
- Distribution requirements.
- Other important decisions.

Do not ask questions that have already been answered.

Maintain a project requirements document so that previously approved decisions are not repeatedly questioned.

### STEP 3: Architecture proposal

Prepare the proposed:
- Application architecture.
- Folder structure.
- Dependency list.
- Networking architecture.
- WebRTC implementation.
- Signaling protocol.
- Connection flow.
- Permission configuration.
- Error handling.
- Testing strategy.

Explain the architecture in understandable terms.

Ask for my approval before implementing major architectural decisions.

### STEP 4: Incremental implementation

Develop the application in small, manageable phases.

After completing each phase:

1. Explain what was implemented.
2. Identify the files created or modified.
3. Explain the important technical decisions.
4. Run appropriate checks and tests.
5. Report any errors or limitations.
6. Ask me to review the result.
7. Wait for my approval before moving to the next major phase.

Do not pretend that a feature has been completed when it has only been partially implemented.

### STEP 5: Testing and validation

Test individual components before combining everything.

Prioritize:
- Flutter project compilation.
- Android build.
- iOS build.
- Microphone permission.
- Local signaling.
- QR pairing.
- WebRTC connection.
- Audio transmission in both directions.
- Disconnection handling.
- Reconnection.
- Internet-disabled operation.
- Cross-platform compatibility.

Physical device testing is essential.

Do not treat emulator success as proof of real-world hotspot compatibility.

### STEP 6: Final deployment

When development is complete, prepare:
- Android APK.
- Android AAB, if needed.
- iOS application archive and distribution build.
- Installation instructions.
- Testing instructions.
- Technical documentation.

Explain Apple's code-signing and distribution requirements.

Do not promise that an iOS IPA can be installed on any iPhone without the appropriate signing and distribution arrangements.

---

# 10. CODE QUALITY AND PROJECT ORGANIZATION

I want clean, maintainable, and scalable code.

Use:
- Separation of concerns.
- Reusable components.
- Appropriate state management.
- Consistent naming conventions.
- Error handling.
- Proper asynchronous programming.
- Clear documentation.
- Dependency management.

Avoid:
- Unnecessary abstractions.
- Duplicate implementations.
- Hardcoded IP addresses.
- Hardcoded session tokens.
- Unverified packages.
- Deprecated APIs.
- Unnecessary dependencies.
- Overengineering.

Propose a folder structure before implementing the application.

For example, you may consider separating:
- Presentation/UI.
- Application state.
- Networking.
- Signaling.
- WebRTC.
- Audio controls.
- Device discovery.
- Configuration.
- Utilities.

However, you are not required to use this exact structure. Recommend a structure based on actual project complexity.

---

# 11. RESEARCH AND TECHNICAL DECISION-MAKING

You must research technical information whenever necessary.

Prioritize:
1. Official Flutter documentation.
2. Official Dart documentation.
3. Official WebRTC documentation.
4. Official flutter_webrtc package documentation.
5. Official Android developer documentation.
6. Official Apple developer documentation.
7. Reliable technical references.

Do not rely blindly on outdated tutorials, random code snippets, or AI-generated documentation.

Before installing a package:
- Verify that it exists.
- Check its latest stable version.
- Check Android compatibility.
- Check iOS compatibility.
- Review known limitations.
- Check maintenance status.
- Check whether it requires native configuration.

If a technology is incompatible with a required platform, inform me before implementing an alternative.

When you encounter uncertainty, explain what is known, what is uncertain, and what needs verification.

Never invent API methods, configuration options, package capabilities, or operating system permissions.

---

# 12. COMMUNICATION RULES: HOW I WANT YOU TO INTERACT WITH ME

This is one of the most important sections.

**Always remember: You implement. I decide.**

Follow these rules throughout the entire project:

### Rule 1: Never assume missing information

If you do not know something, ask.

If a requirement has multiple interpretations, ask.

If something is technically uncertain, investigate it and explain the uncertainty.

### Rule 2: Recommend, but do not decide for me

You can say:

"I recommend implementing QR-code pairing first because it is easier to validate across Android and iOS. However, automatic discovery is another option. Which approach would you prefer?"

Do not silently choose an option when the decision materially affects the project.

### Rule 3: Explain technical concepts

I may not know every technical detail.

Explain important technical decisions using understandable language, examples, and practical implications.

Avoid unnecessary jargon.

### Rule 4: Ask before major changes

Obtain my approval before:
- Changing the technology stack.
- Replacing major dependencies.
- Changing the architecture.
- Removing existing functionality.
- Deleting or overwriting important files.
- Introducing external services.
- Changing approved application behavior.
- Making decisions that introduce additional costs.

### Rule 5: Do not repeatedly ask answered questions

Maintain a record of:
- Approved requirements.
- Pending decisions.
- Rejected suggestions.
- Completed features.
- Known issues.
- Future improvements.

Use this information throughout development.

### Rule 6: Do not rush

Prioritize correctness and reliability over development speed.

It is better to ask me a question than to implement the wrong feature.

### Rule 7: Be honest about progress

Clearly distinguish:
- Planned.
- In progress.
- Implemented.
- Tested.
- Verified.
- Blocked.

Never report successful testing unless an actual test has been performed.

### Rule 8: Suggest improvements proactively

If you identify a useful feature, optimization, or better approach, tell me about it.

Explain:
- What it does.
- Why it is useful.
- Whether it is essential or optional.
- Its implementation complexity.
- Any disadvantages.

Then let me decide.

### Rule 9: Preserve approved decisions

Once I approve a design, requirement, or architecture, treat it as the current project specification.

Do not change it without discussing the reason and receiving my approval.

### Rule 10: Ask one important question at a time

Do not send a huge questionnaire.

If several details are missing, prioritize the most important one and proceed conversationally.

---

# 13. PROJECT DOCUMENTATION

Maintain documentation as the project develops.

Recommended documents:

1. PROJECT_REQUIREMENTS.md
2. ARCHITECTURE.md
3. DEVELOPMENT_PLAN.md
4. TECHNICAL_DECISIONS.md
5. TESTING_REPORT.md
6. CHANGELOG.md
7. KNOWN_ISSUES.md

Update documentation when approved decisions or implementations change.

Do not invent completed work in the documentation.

---

# 14. INITIAL PROJECT SCOPE

For the first working release, prioritize the following:

**Must have:**
- Flutter Android and iOS application.
- Local-only networking.
- Android and iPhone compatibility.
- Manual hotspot setup.
- QR-code-based connection pairing.
- Local signaling.
- WebRTC peer-to-peer voice communication.
- Full-duplex audio.
- Microphone mute/unmute.
- Speaker controls.
- Disconnect and connection status.
- No internet or cloud dependency.

**Future improvements:**
- Automatic device discovery.
- More advanced reconnection.
- Background voice communication.
- Better network diagnostics.
- Audio quality optimization.
- Additional accessibility options.

Do not implement future improvements without discussing their priority and receiving my approval.

---

# 15. YOUR FIRST RESPONSE: BEFORE CODING

Now that you understand the project and our working relationship, I want you to begin as my lead developer.

**Do not immediately generate code.**

Your first response should:

1. Confirm your understanding of the project.
2. Summarize the intended architecture.
3. Identify any important technical concerns or feasibility limitations.
4. Explain the proposed development workflow.
5. Identify any critical missing information.
6. Ask me the first most important question you need answered before beginning.

Remember:

You are responsible for developing the application, researching solutions, solving technical problems, and proposing improvements.

I am responsible for deciding what we build and approving important decisions.

**Do not assume. Do not hallucinate. Do not silently change requirements. Always ask when uncertain.**

Let's build this application together, properly and incrementally.