import Foundation

/**
 * CALLS ON APPLE'S iPHONE SIMULATOR, WHICH HOLDS NONE.
 *
 * It has no call screen, so the system ends every call there a moment after it
 * starts. It also runs the phone's audio service inside the app, and opening a
 * call's microphone there can make that service stop the app some seconds later
 * (seen on iOS 26.4, December 2026). So GraineCalls asks neither for a call on
 * the simulator: the call ends `failed` at once, and says this — to the app,
 * on the call screen and in the log.
 */
enum SimulatorCalls {
    /// Whether this build runs on the simulator: settled when the app is compiled, and false in every build for a phone.
    static var here: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// Why the call failed, for the app's listener (`GraineCallOutcome.failed`) and the log.
    static let failure = "Calls need a real iPhone: the iOS Simulator has no call screen and ends every call as it starts."

    /// The same on the call screen, in the place of "Call failed".
    static let status = "Calls need a real iPhone"

    /// How long the call screen says it, in seconds: long enough to read ("Call failed" shows for one).
    static let holdSeconds: TimeInterval = 4
}
