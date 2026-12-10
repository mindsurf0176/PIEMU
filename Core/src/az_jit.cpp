// JIT availability detection. Licensed under GPLv2 or any later version.

#include <atomic>
#include <cstdlib>
#include <cstring>

#include "az_internal.h"
#include "common/logging/log.h"

#if defined(__APPLE__) && !defined(AZIOS_APPSTORE)
#include <TargetConditionals.h>
#include <mach/mach.h>
#include <sys/mman.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <unistd.h>

extern "C" int csops(pid_t pid, unsigned int ops, void* useraddr, size_t usersize);
#endif

namespace AzIOS {

namespace {
#if defined(__APPLE__) && !defined(AZIOS_APPSTORE)
constexpr unsigned int CS_OPS_STATUS = 0;
constexpr uint32_t CS_DEBUGGED = 0x10000000;

bool IsDebugged(bool& status_readable) {
    uint32_t flags = 0;
    status_readable = csops(getpid(), CS_OPS_STATUS, &flags, sizeof(flags)) == 0;
    return status_readable && (flags & CS_DEBUGGED) != 0;
}

bool IsTraced() {
    struct kinfo_proc info;
    std::memset(&info, 0, sizeof(info));
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(mib, 4, &info, &size, nullptr, 0) != 0) {
        return false;
    }
    return (info.kp_proc.p_flag & 0x00000800 /* P_TRACED */) != 0;
}

/// Same probe as oaknut's ios_jit::LegacyJitWorks(): can this process still turn its own pages
/// executable? On TXM devices (A15+ on iOS 26) mprotect(PROT_EXEC) "succeeds" but the execute
/// bit is stripped, so the resulting protection is read back. Nothing is executed.
bool LegacyJitWorks() {
    const size_t size = 16 * 1024;
    void* p = mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
    if (p == MAP_FAILED) {
        return false;
    }
    *static_cast<uint32_t*>(p) = 0xD65F03C0; // ret
    bool ok = mprotect(p, size, PROT_READ | PROT_EXEC) == 0;
    if (ok) {
        vm_address_t address = reinterpret_cast<vm_address_t>(p);
        vm_size_t region_size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t object = MACH_PORT_NULL;
        ok = vm_region_64(mach_task_self(), &address, &region_size, VM_REGION_BASIC_INFO_64,
                          reinterpret_cast<vm_region_info_t>(&info), &count, &object) == KERN_SUCCESS &&
             (info.protection & VM_PROT_EXECUTE) != 0;
    }
    munmap(p, size);
    return ok;
}
#endif
} // namespace

AZJitStatus DetectJit(bool report) {
#if defined(AZIOS_APPSTORE)
    if (report) {
        LOG_INFO(Frontend, "JIT probe: unavailable in this build");
    }
    return AZ_JIT_DISABLED_BUILD;
#elif defined(__APPLE__) && TARGET_OS_IPHONE
    // Must agree with oaknut's ios_jit::GetMode(); the probe does not execute generated code.
    const char* mode = std::getenv("OAKNUT_IOS_JIT_MODE");
    const bool universal = mode && std::strcmp(mode, "universal") == 0;
    const bool legacy = mode && std::strcmp(mode, "legacy") == 0;
    bool status_readable = false;
    const bool debugged = IsDebugged(status_readable);
    const bool traced = (debugged || report) && IsTraced();
    const auto finish = [&](AZJitStatus result, const char* executable_pages) {
        if (report) {
            LOG_INFO(Frontend,
                     "JIT probe: signature_readable={}, signature_debugged={}, debugger_attached={}, "
                     "executable_pages={}, mode={}, result={}",
                     status_readable, debugged, traced, executable_pages,
                     universal ? "universal" : (legacy ? "legacy" : "auto"), static_cast<int>(result));
        }
        return result;
    };
    if (!debugged) {
        return finish(AZ_JIT_UNAVAILABLE, "not-tested");
    }
    if (universal) {
        // The script path must not run without a debugger handling its breakpoint requests.
        return finish(traced ? AZ_JIT_TXM_SCRIPT : AZ_JIT_UNAVAILABLE, "not-tested");
    }
    const bool legacy_ok = LegacyJitWorks();
    if (legacy_ok) {
        return finish(AZ_JIT_LEGACY, "allowed");
    }
    // Automatic mode can fall back to a debugger script, but explicit legacy mode cannot.
    return finish(!legacy && traced ? AZ_JIT_TXM_SCRIPT : AZ_JIT_UNAVAILABLE, "denied");
#else
    // Desktop hosts (unit tests) can always map executable memory.
    (void)report;
    return AZ_JIT_LEGACY;
#endif
}

} // namespace AzIOS

namespace AzIOS {
namespace {
std::atomic<int> g_session_jit{-1};
}
void SetSessionJit(AZJitStatus status) {
    g_session_jit = static_cast<int>(status);
}
} // namespace AzIOS

extern "C" AZJitStatus az_jit_status(void) {
    // While a game runs, report what it actually runs with.
    const int session = AzIOS::g_session_jit.load();
    if (session >= 0) {
        return static_cast<AZJitStatus>(session);
    }
    return AzIOS::DetectJit();
}

extern "C" void az_log_jit_diagnostics(void) {
    AzIOS::DetectJit(true);
}
