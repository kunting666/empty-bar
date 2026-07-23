import AppKit

MainActor.assumeIsolated {
    if CommandLine.arguments.contains("--self-test") {
        runSelfTests()
        exit(EXIT_SUCCESS)
    }

    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(ApplicationLifecyclePolicy.activationPolicy)
    application.run()
    withExtendedLifetime(delegate) {}
}
