// ViceHook xinput1_4 proxy for macOS/Wine (CrossOver on Apple Silicon):
// 1. Forwards all 13 XInput exports cleanly to C:\Windows\System32\xinput1_4.dll.
// 2. Loads ViceHook.dll from ../mods (or ./mods).
// 3. Patches MSVC GetCurrentFiber() (`mov rax, gs:[0x20]`, 9 bytes) in memory to read
//    TEB->FiberData properly via `mov rXX, gs:[0x30]; mov rXX, [rXX + 0x20]`!
//    On macOS Wine/CrossOver, gs:[0x20] reads Darwin pthread TSD (0x8FF) instead of TEB+0x20,
//    which made ViceHook's IsThreadAFiber()/GetCurrentFiber()/scriptWait() return early and spin.
#include <windows.h>
#include <share.h>
#include <stdint.h>
#include <cstdio>
#include <cstring>
#include <string>

namespace {

HMODULE g_self;
FILE* g_log = nullptr;

void logf(const char* fmt, ...) {
    if (!g_log) return;
    va_list ap;
    va_start(ap, fmt);
    vfprintf(g_log, fmt, ap);
    fprintf(g_log, "\n");
    fflush(g_log);
    va_end(ap);
}

// ---- XInput forwarding ----
enum Fn { kEnable, kAudioIds, kBattery, kCaps, kKeystroke, kState, kSetState,
          kStateEx, kWaitGuide, kCancelGuide, kPowerOff, kBaseBus, kCapsEx, kCount };
const char* const kNames[kCount] = {"XInputEnable", "XInputGetAudioDeviceIds", "XInputGetBatteryInformation",
                                    "XInputGetCapabilities", "XInputGetKeystroke", "XInputGetState", "XInputSetState",
                                    nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
const WORD kOrdinals[kCount] = {0, 0, 0, 0, 0, 0, 0, 100, 101, 102, 103, 104, 108};
FARPROC g_fn[kCount];
INIT_ONCE g_once = INIT_ONCE_STATIC_INIT;

BOOL CALLBACK resolve(PINIT_ONCE, void*, void**) {
    wchar_t path[MAX_PATH];
    UINT n = GetSystemDirectoryW(path, MAX_PATH);
    if (n == 0 || n > MAX_PATH - 16) return TRUE;
    wcscat_s(path, L"\\xinput1_4.dll");
    HMODULE real = LoadLibraryExW(path, nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!real || real == g_self) return TRUE;
    for (int i = 0; i < kCount; i++)
        g_fn[i] = GetProcAddress(real, kNames[i] ? kNames[i] : MAKEINTRESOURCEA(kOrdinals[i]));
    return TRUE;
}
template <class F> F real(Fn i) {
    InitOnceExecuteOnce(&g_once, resolve, nullptr, nullptr);
    return reinterpret_cast<F>(g_fn[i]);
}

// ---- macOS gs:[0x20] GetCurrentFiber() live memory patcher ----
static void* allocNear(uintptr_t center, SIZE_T size) {
    const uintptr_t step = 0x10000;
    for (uintptr_t off = step; off < 0x40000000ull; off += step) {
        if (center > off) {
            void* p = VirtualAlloc(reinterpret_cast<void*>((center - off) & ~uintptr_t(0xFFFF)), size,
                                   MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
            if (p) return p;
        }
        void* p = VirtualAlloc(reinterpret_cast<void*>((center + off) & ~uintptr_t(0xFFFF)), size,
                               MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
        if (p) return p;
    }
    return nullptr;
}

// Patches `65 {48|4C} 8B <modrm=(04+8*r)> 25 20 00 00 00` (`mov reg, gs:[0x20]`)
// into `call rel32; nop; nop; nop; nop` targeting a stub:
// `65 {48|4C} 8B <04+8*r> 25 30 00 00 00 ; {48|49|4C|4D} 8B <40+r> 20 ; C3`
static int patchGs20(HMODULE mod, const char* label) {
    if (!mod) return 0;
    auto* base = reinterpret_cast<uint8_t*>(mod);
    auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE) return 0;
    auto* nt = reinterpret_cast<IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
    if (nt->Signature != IMAGE_NT_SIGNATURE) return 0;

    auto* sec = IMAGE_FIRST_SECTION(nt);
    uint8_t* stubPage = nullptr;
    size_t stubUsed = 0;
    void* stubs[16] = {}; // one stub per rXX register (0..15)
    int count = 0;

    for (WORD s = 0; s < nt->FileHeader.NumberOfSections; ++s) {
        if (!(sec[s].Characteristics & IMAGE_SCN_MEM_EXECUTE)) continue;
        uint8_t* code = base + sec[s].VirtualAddress;
        size_t len = sec[s].Misc.VirtualSize;
        if (len < 9) continue;

        for (size_t i = 0; i + 9 <= len; ++i) {
            if (code[i] != 0x65) continue;
            uint8_t rex = code[i + 1];
            if (rex != 0x48 && rex != 0x4C) continue;
            if (code[i + 2] != 0x8B) continue;
            uint8_t modrm = code[i + 3];
            if ((modrm & 0xC7) != 0x04) continue;
            if (code[i + 4] != 0x25) continue;
            uint32_t disp = 0;
            memcpy(&disp, code + i + 5, 4);
            if (disp != 0x20) continue;

            int reg3 = (modrm >> 3) & 7;
            int regIdx = reg3 | ((rex & 4) ? 8 : 0); // 0=rax .. 15=r15
            if (regIdx == 4) continue; // skip rsp

            if (!stubs[regIdx]) {
                if (!stubPage || stubUsed + 32 > 4096) {
                    stubPage = static_cast<uint8_t*>(allocNear(reinterpret_cast<uintptr_t>(code + i), 4096));
                    stubUsed = 0;
                    if (!stubPage) {
                        logf("%s: failed to allocate near code page!", label);
                        return count;
                    }
                }
                uint8_t* st = stubPage + stubUsed;
                size_t k = 0;
                // 1) mov rXX, gs:[0x30]
                st[k++] = 0x65;
                st[k++] = rex;
                st[k++] = 0x8B;
                st[k++] = modrm;
                st[k++] = 0x25;
                uint32_t d30 = 0x30;
                memcpy(st + k, &d30, 4);
                k += 4;
                // 2) mov rXX, [rXX + 0x20]
                // REX: 0x48 | (R=reg>=8 ? 4 : 0) | (B=reg>=8 ? 1 : 0)
                st[k++] = static_cast<uint8_t>(0x48 | ((regIdx >= 8) ? 5 : 0));
                st[k++] = 0x8B;
                // ModRM: mod=01 (disp8), reg=reg3, rm=reg3 -> NOTE if reg3==4/12(r12): SIB needed!
                if (reg3 == 4) {
                    st[k++] = static_cast<uint8_t>(0x40 | (reg3 << 3) | 4);
                    st[k++] = 0x24;
                } else {
                    st[k++] = static_cast<uint8_t>(0x40 | (reg3 << 3) | reg3);
                }
                st[k++] = 0x20;
                st[k++] = 0xC3; // ret
                stubs[regIdx] = st;
                stubUsed += (k + 15) & ~size_t(15);
            }

            intptr_t delta = reinterpret_cast<uint8_t*>(stubs[regIdx]) - (code + i + 5);
            if (delta < INT32_MIN || delta > INT32_MAX) {
                logf("%s: stub out of rel32 range at +0x%zx", label, size_t(sec[s].VirtualAddress + i));
                continue;
            }
            DWORD old = 0;
            if (!VirtualProtect(code + i, 9, PAGE_EXECUTE_READWRITE, &old)) continue;
            code[i] = 0xE8;
            int32_t rel = static_cast<int32_t>(delta);
            memcpy(code + i + 1, &rel, 4);
            code[i + 5] = 0x90;
            code[i + 6] = 0x90;
            code[i + 7] = 0x90;
            code[i + 8] = 0x90;
            VirtualProtect(code + i, 9, old, &old);
            FlushInstructionCache(GetCurrentProcess(), code + i, 9);
            logf("%s: patched gs:[0x20] (reg=%d) at +0x%zx -> %p", label, regIdx,
                 size_t(sec[s].VirtualAddress + i), stubs[regIdx]);
            ++count;
        }
    }
    return count;
}

using LoadLibExWFn = HMODULE(WINAPI*)(LPCWSTR, HANDLE, DWORD);
static LoadLibExWFn g_origLoadLibraryExW = nullptr;

HMODULE WINAPI hkLoadLibraryExW(LPCWSTR lpLibFileName, HANDLE hFile, DWORD dwFlags) {
    HMODULE m = g_origLoadLibraryExW(lpLibFileName, hFile, dwFlags);
    if (m && !(dwFlags & (LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE | LOAD_LIBRARY_AS_DATAFILE_EXCLUSIVE))) {
        char utf8[MAX_PATH] = "";
        if (lpLibFileName) WideCharToMultiByte(CP_UTF8, 0, lpLibFileName, -1, utf8, MAX_PATH, nullptr, nullptr);
        const char* baseName = strrchr(utf8, '\\');
        baseName = baseName ? baseName + 1 : utf8;
        int n = patchGs20(m, baseName);
        if (n > 0) logf("plugin hook: patched %d gs:[0x20] site(s) in %s", n, baseName);
    }
    return m;
}

void hookLoadLibraryExW(HMODULE vh) {
    auto* base = reinterpret_cast<uint8_t*>(vh);
    auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
    auto* nt = reinterpret_cast<IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
    auto& dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
    if (!dir.VirtualAddress) return;
    auto* imp = reinterpret_cast<IMAGE_IMPORT_DESCRIPTOR*>(base + dir.VirtualAddress);
    for (; imp->Name; ++imp) {
        const char* dll = reinterpret_cast<const char*>(base + imp->Name);
        if (_stricmp(dll, "KERNEL32.dll") != 0) continue;
        auto* oft = reinterpret_cast<IMAGE_THUNK_DATA64*>(base + (imp->OriginalFirstThunk ? imp->OriginalFirstThunk : imp->FirstThunk));
        auto* ft = reinterpret_cast<IMAGE_THUNK_DATA64*>(base + imp->FirstThunk);
        for (; oft->u1.AddressOfData; ++oft, ++ft) {
            if (IMAGE_SNAP_BY_ORDINAL64(oft->u1.Ordinal)) continue;
            const char* name = reinterpret_cast<IMAGE_IMPORT_BY_NAME*>(base + oft->u1.AddressOfData)->Name;
            if (strcmp(name, "LoadLibraryExW") == 0) {
                g_origLoadLibraryExW = reinterpret_cast<LoadLibExWFn>(ft->u1.Function);
                DWORD old = 0;
                if (VirtualProtect(&ft->u1.Function, sizeof(void*), PAGE_READWRITE, &old)) {
                    ft->u1.Function = reinterpret_cast<ULONG_PTR>(&hkLoadLibraryExW);
                    VirtualProtect(&ft->u1.Function, sizeof(void*), old, &old);
                    logf("ViceHook IAT LoadLibraryExW hooked (%p -> %p)", g_origLoadLibraryExW, &hkLoadLibraryExW);
                }
                return;
            }
        }
    }
}

std::wstring folderOf(const std::wstring& path) {
    size_t cut = path.find_last_of(L"\\/");
    return cut == std::wstring::npos ? std::wstring() : path.substr(0, cut);
}
bool isFile(const std::wstring& path) {
    DWORD a = GetFileAttributesW(path.c_str());
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

DWORD WINAPI loadViceHook(void*) {
    if (GetModuleHandleW(L"ViceHook.dll")) return 0;
    wchar_t self[MAX_PATH], executable[MAX_PATH];
    DWORD n = GetModuleFileNameW(g_self, self, MAX_PATH);
    if (n == 0 || n >= MAX_PATH) return 0;
    n = GetModuleFileNameW(nullptr, executable, MAX_PATH);
    if (n == 0 || n >= MAX_PATH) return 0;
    const wchar_t* name = wcsrchr(executable, L'\\');
    const bool vodka = _wcsicmp(name ? name + 1 : executable, L"vodka.exe") == 0;
    const std::wstring here = folderOf(self);
    std::wstring mods = here + L"\\mods";
    const std::wstring parent = folderOf(here);
    if (!vodka && !parent.empty() && isFile(parent + L"\\mods\\ViceHook.dll"))
        mods = parent + L"\\mods";
    const std::wstring dll = mods + L"\\ViceHook.dll";
    if (!isFile(dll)) return 0;

    g_log = _wfsopen((mods + L"\\ViceHookMacFix.log").c_str(), L"w", _SH_DENYNO);
    // Log diagnostic comparison of gs:[0x20] vs *(TEB + 0x20) on this thread
    uintptr_t rawGs20 = 0, teb = 0, tebFiber = 0;
    __asm__ __volatile__("movq %%gs:0x20, %0; movq %%gs:0x30, %1" : "=r"(rawGs20), "=r"(teb));
    if (teb) tebFiber = *reinterpret_cast<uintptr_t*>(teb + 0x20);
    logf("diag: gs:[0x20]=0x%llx teb=0x%llx *(teb+0x20)=0x%llx",
         (unsigned long long)rawGs20, (unsigned long long)teb, (unsigned long long)tebFiber);

    HMODULE vh = LoadLibraryExW(dll.c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
    if (vh) {
        int nPatched = patchGs20(vh, "ViceHook.dll");
        hookLoadLibraryExW(vh);
        logf("ViceHook.dll loaded=%p patched_gs20=%d", vh, nPatched);
    }
    DWORD err = vh ? 0 : GetLastError();
    if (FILE* f = _wfsopen((mods + L"\\ViceHookLoader.log").c_str(), L"w", _SH_DENYNO)) {
        if (vh) fwprintf(f, L"loaded %ls into %ls (macOS gs:[0x20] TEB fiber fix)\n", dll.c_str(), self);
        else fwprintf(f, L"could not load %ls (error %lu)\n", dll.c_str(), err);
        fclose(f);
    }
    return 0;
}

} // namespace

extern "C" {
void WINAPI vhXInputEnable(BOOL enable) { if (auto f = real<void(WINAPI*)(BOOL)>(kEnable)) f(enable); }
DWORD WINAPI vhXInputGetAudioDeviceIds(DWORD u, LPWSTR r, UINT* rc, LPWSTR c, UINT* cc) { auto f = real<DWORD(WINAPI*)(DWORD,LPWSTR,UINT*,LPWSTR,UINT*)>(kAudioIds); return f ? f(u,r,rc,c,cc) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetBatteryInformation(DWORD u, BYTE t, void* i) { auto f = real<DWORD(WINAPI*)(DWORD,BYTE,void*)>(kBattery); return f ? f(u,t,i) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetCapabilities(DWORD u, DWORD fl, void* c) { auto f = real<DWORD(WINAPI*)(DWORD,DWORD,void*)>(kCaps); return f ? f(u,fl,c) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetKeystroke(DWORD u, DWORD r, void* k) { auto f = real<DWORD(WINAPI*)(DWORD,DWORD,void*)>(kKeystroke); return f ? f(u,r,k) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetState(DWORD u, void* s) { auto f = real<DWORD(WINAPI*)(DWORD,void*)>(kState); return f ? f(u,s) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputSetState(DWORD u, void* v) { auto f = real<DWORD(WINAPI*)(DWORD,void*)>(kSetState); return f ? f(u,v) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetStateEx(DWORD u, void* s) { auto f = real<DWORD(WINAPI*)(DWORD,void*)>(kStateEx); return f ? f(u,s) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputWaitForGuideButton(DWORD u, DWORD fl, void* l) { auto f = real<DWORD(WINAPI*)(DWORD,DWORD,void*)>(kWaitGuide); return f ? f(u,fl,l) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputCancelGuideButtonWait(DWORD u) { auto f = real<DWORD(WINAPI*)(DWORD)>(kCancelGuide); return f ? f(u) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputPowerOffController(DWORD u) { auto f = real<DWORD(WINAPI*)(DWORD)>(kPowerOff); return f ? f(u) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetBaseBusInformation(DWORD u, void* i) { auto f = real<DWORD(WINAPI*)(DWORD,void*)>(kBaseBus); return f ? f(u,i) : ERROR_DEVICE_NOT_CONNECTED; }
DWORD WINAPI vhXInputGetCapabilitiesEx(DWORD o, DWORD u, DWORD fl, void* c) { auto f = real<DWORD(WINAPI*)(DWORD,DWORD,DWORD,void*)>(kCapsEx); return f ? f(o,u,fl,c) : ERROR_DEVICE_NOT_CONNECTED; }
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, void*) {
    if (reason != DLL_PROCESS_ATTACH) return TRUE;
    g_self = inst;
    DisableThreadLibraryCalls(inst);
    if (HANDLE t = CreateThread(nullptr, 0, loadViceHook, nullptr, 0, nullptr)) CloseHandle(t);
    return TRUE;
}
