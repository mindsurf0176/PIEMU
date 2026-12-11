// Minimal headless platform for melonDS 1.0. GPL-3.0-or-later.
#include "Platform.h"
#include <chrono>
#include <condition_variable>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <thread>
#include <sys/stat.h>

void piemu_melonds_write_save(const unsigned char*, unsigned, void*);
namespace melonDS::Platform {
static thread_local std::string localDirectory;
void SetLocalDirectory(const std::string& path) { localDirectory = path; }
struct FileHandle { FILE* file; };
std::string GetLocalFilePath(const std::string& path) {
    return path.empty() || path.front() == '/' || localDirectory.empty() ? path : localDirectory + "/" + path;
}
FileHandle* OpenFile(const std::string& path, FileMode mode) {
    const bool write = mode & Write, read = mode & Read;
    const bool exists = FileExists(path);
    if (write && (mode & NoCreate) && !exists) return nullptr;
    const char* flags = !write ? "rb" : (mode & Append) ? (read ? "a+b" : "ab") :
        ((mode & Preserve) && exists) ? "r+b" : (read ? "w+b" : "wb");
    FILE* f = fopen(path.c_str(), flags);
    return f ? new FileHandle{f} : nullptr;
}
FileHandle* OpenLocalFile(const std::string& p, FileMode m) { return OpenFile(GetLocalFilePath(p), m); }
bool FileExists(const std::string& p) { struct stat s; return stat(p.c_str(), &s) == 0 && S_ISREG(s.st_mode); }
bool LocalFileExists(const std::string& p) { return FileExists(GetLocalFilePath(p)); }
bool CheckFileWritable(const std::string& p) { auto* f = OpenFile(p, FileMode(Write | Preserve)); return f && CloseFile(f); }
bool CheckLocalFileWritable(const std::string& p) { return CheckFileWritable(GetLocalFilePath(p)); }
bool CloseFile(FileHandle* f) { if (!f) return false; bool ok = fclose(f->file) == 0; delete f; return ok; }
bool IsEndOfFile(FileHandle* f) { return feof(f->file); }
bool FileReadLine(char* s, int n, FileHandle* f) { return fgets(s, n, f->file) != nullptr; }
bool FileSeek(FileHandle* f, s64 off, FileSeekOrigin o) { return fseeko(f->file, off, o == FileSeekOrigin::Start ? SEEK_SET : o == FileSeekOrigin::End ? SEEK_END : SEEK_CUR) == 0; }
void FileRewind(FileHandle* f) { rewind(f->file); }
u64 FileRead(void* p, u64 s, u64 n, FileHandle* f) { return fread(p, s, n, f->file); }
bool FileFlush(FileHandle* f) { return fflush(f->file) == 0; }
u64 FileWrite(const void* p, u64 s, u64 n, FileHandle* f) { return fwrite(p, s, n, f->file); }
u64 FileWriteFormatted(FileHandle* f, const char* fmt, ...) { va_list a; va_start(a, fmt); int n = vfprintf(f->file, fmt, a); va_end(a); return n < 0 ? 0 : n; }
u64 FileLength(FileHandle* f) { auto pos = ftello(f->file); if (pos < 0 || fseeko(f->file, 0, SEEK_END)) return 0; auto end = ftello(f->file); fseeko(f->file, pos, SEEK_SET); return end < 0 ? 0 : end; }
void Log(LogLevel level, const char* fmt, ...) { if (level < Warn) return; va_list a; va_start(a, fmt); vfprintf(stderr, fmt, a); va_end(a); }
void SignalStop(StopReason, void*) {}
struct Thread { std::thread thread; };
Thread* Thread_Create(std::function<void()> f) { return new Thread{std::thread(std::move(f))}; }
void Thread_Wait(Thread* t) { if (t && t->thread.joinable()) t->thread.join(); }
void Thread_Free(Thread* t) { Thread_Wait(t); delete t; }
struct Semaphore { std::mutex mutex; std::condition_variable cv; unsigned count = 0; };
Semaphore* Semaphore_Create() { return new Semaphore; }
void Semaphore_Free(Semaphore* s) { delete s; }
void Semaphore_Reset(Semaphore* s) { std::lock_guard<std::mutex> l(s->mutex); s->count = 0; }
void Semaphore_Wait(Semaphore* s) { std::unique_lock<std::mutex> l(s->mutex); s->cv.wait(l, [&]{ return s->count > 0; }); --s->count; }
bool Semaphore_TryWait(Semaphore* s, int ms) { std::unique_lock<std::mutex> l(s->mutex); if (!s->cv.wait_for(l, std::chrono::milliseconds(ms), [&]{ return s->count > 0; })) return false; --s->count; return true; }
void Semaphore_Post(Semaphore* s, int n) { if (n <= 0) return; { std::lock_guard<std::mutex> l(s->mutex); s->count += n; } s->cv.notify_all(); }
struct Mutex { std::mutex mutex; };
Mutex* Mutex_Create() { return new Mutex; }
void Mutex_Free(Mutex* m) { delete m; }
void Mutex_Lock(Mutex* m) { m->mutex.lock(); }
void Mutex_Unlock(Mutex* m) { m->mutex.unlock(); }
bool Mutex_TryLock(Mutex* m) { return m->mutex.try_lock(); }
void Sleep(u64 us) { std::this_thread::sleep_for(std::chrono::microseconds(us)); }
u64 GetUSCount() { return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
u64 GetMSCount() { return GetUSCount() / 1000; }
void WriteNDSSave(const u8* p, u32 n, u32, u32, void* u) { piemu_melonds_write_save(p, n, u); }
void WriteGBASave(const u8*, u32, u32, u32, void*) {}
void WriteFirmware(const Firmware&, u32, u32, void*) {}
void WriteDateTime(int, int, int, int, int, int, void*) {}
void MP_Begin(void*) {}
void MP_End(void*) {}
int MP_SendPacket(u8*, int, u64, void*) { return 0; }
int MP_RecvPacket(u8*, u64*, void*) { return 0; }
int MP_SendCmd(u8*, int, u64, void*) { return 0; }
int MP_SendReply(u8*, int, u64, u16, void*) { return 0; }
int MP_SendAck(u8*, int, u64, void*) { return 0; }
int MP_RecvHostPacket(u8*, u64*, void*) { return 0; }
u16 MP_RecvReplies(u8*, u64, u16, void*) { return 0; }
int Net_SendPacket(u8*, int, void*) { return 0; }
int Net_RecvPacket(u8*, void*) { return 0; }
void Camera_Start(int, void*) {}
void Camera_Stop(int, void*) {}
void Camera_CaptureFrame(int, u32* f, int w, int h, bool, void*) { if (f && w > 0 && h > 0) memset(f, 0, size_t(w) * h * sizeof(u32)); }
bool Addon_KeyDown(KeyType, void*) { return false; }
void Addon_RumbleStart(u32, void*) {}
void Addon_RumbleStop(void*) {}
float Addon_MotionQuery(MotionQueryType, void*) { return 0; }
DynamicLibrary* DynamicLibrary_Load(const char*) { return nullptr; }
void DynamicLibrary_Unload(DynamicLibrary*) {}
void* DynamicLibrary_LoadFunction(DynamicLibrary*, const char*) { return nullptr; }
}
