import Foundation
import LocalAuthentication

let reason = CommandLine.arguments.dropFirst().joined(separator: " ")
let context = LAContext()
var error: NSError?
guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
    FileHandle.standardError.write("Touch ID is not available on this machine.\n".data(using: .utf8)!)
    exit(2)
}
let done = DispatchSemaphore(value: 0)
var approved = false
context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { ok, _ in
    approved = ok
    done.signal()
}
done.wait()
exit(approved ? 0 : 1)
