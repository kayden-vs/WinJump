#include <shellapi.h>

// Resolve only indexed app identities, never arbitrary file results. The single
// worker owns shell calls. Drawing always returns immediately on cache misses.
#include <shlobj.h>
#include <string>
#include <deque>
#include <mutex>
struct AppIcons {
    std::mutex lock;
    std::map<std::wstring,HICON> known;
    std::deque<std::pair<std::wstring, HWND>> pending;
    bool running = false;
};
static AppIcons& cache() {
    static auto *icons = new AppIcons;
    return *icons;
}
static void CALLBACK fetchIcons(PTP_CALLBACK_INSTANCE,void*) {
    auto& c=cache();
    HRESULT hr=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    for(;;) {
        std::wstring path;
        HWND owner;
        {
            std::lock_guard g(c.lock);
            if(c.pending.empty()) {c.running=false;break;}
            path=std::move(c.pending.front().first);
            owner=c.pending.front().second;
            c.pending.pop_front();
        }
        SHFILEINFOW info{};
        PIDLIST_ABSOLUTE pid=nullptr;
        if(SUCCEEDED(SHParseDisplayName(path.c_str(),nullptr,&pid,0,nullptr))) {
            SHGetFileInfoW(reinterpret_cast<PCWSTR>(pid),0,&info,sizeof info,
                SHGFI_ICON|SHGFI_LARGEICON|SHGFI_PIDL);
            CoTaskMemFree(pid);
        }
        {
            std::lock_guard g(c.lock);
            c.known[path]=info.hIcon;
        }
        if(info.hIcon) PostMessageW(owner,WM_APP+0x5B,0,0);
    }
    if(SUCCEEDED(hr)) CoUninitialize();
}
extern "C" __declspec(dllexport) int AppIcon(HWND owner,HDC dc,LPCWSTR path,int x,int y,int sz){
    if(!path || !*path || sz<1 || sz>192) return 0;
    auto& c=cache();
    HICON icon;
    {
        std::lock_guard g(c.lock);
        auto it=c.known.find(path);
        if(it==c.known.end()){
            if(c.known.size()>=192 || c.pending.size()>=16) return 0;
            c.known.emplace(path,nullptr);
            c.pending.emplace_back(path,owner);
            if(!c.running) c.running=!!TrySubmitThreadpoolCallback(fetchIcons,nullptr,nullptr);
            return 0;
        }
        icon=it->second;
    }
    return icon && DrawIconEx(dc,x,y,icon,sz,sz,0,nullptr,DI_NORMAL);
}
