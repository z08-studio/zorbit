// SwiftPM's test host can be arm64-only even when the test bundles are x86_64.
// This optional command-line host loads a bundle built for its own architecture.
import Foundation
import Testing

@main
struct TestMain {
    static func main() async throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_TEST_BUNDLE"],
            let tests = Bundle(path: path)
        else { throw CocoaError(.fileNoSuchFile) }
        try tests.loadAndReturnError()
        let code: CInt = await Testing.__swiftPMEntryPoint()
        exit(code)
    }
}
