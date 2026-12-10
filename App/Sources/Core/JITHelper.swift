import AzaharCore

/// Runtime execution mode helper (App Store builds always run in interpreter mode).
enum JITHelper {
    static var status: AZJitStatus { az_jit_status() }

    static var statusText: String {
        "인터프리터 엔진"
    }

    static var isEnabled: Bool { false }
}
