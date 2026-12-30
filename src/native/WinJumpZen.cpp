#define NOMINMAX
#include <windows.h>
#include <shellapi.h>
#include <uiautomation.h>
#include <wrl/client.h>
#include <string>
#include <vector>
#include <cwctype>
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "dwmapi.lib")
#include <dwmapi.h>
using Microsoft::WRL::ComPtr;
using Element = ComPtr<IUIAutomationElement>;
using std::wstring;
constexpr auto zen = L"C:\\Program Files\\Zen Browser\\zen.exe";

wstring id(IUIAutomationElement* el) {
    BSTR s = nullptr;
    if (el) el->get_CurrentAutomationId(&s);
    wstring value = s ? s : L"";
    SysFreeString(s);
    return value;
}

bool isZen(HWND h, DWORD& pid) {
    if (!IsWindowVisible(h) || GetWindow(h,GW_OWNER) ||
        (GetWindowLongW(h,GWL_EXSTYLE) & WS_EX_TOOLWINDOW)) return false;
    DWORD cloak = 0;
    DwmGetWindowAttribute(h,DWMWA_CLOAKED,&cloak,sizeof cloak);
    if (cloak || !GetWindowThreadProcessId(h,&pid)) return false;
    HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid);
    if (!p) return false;
    wchar_t path[1024];
    DWORD len = ARRAYSIZE(path);
    bool match = QueryFullProcessImageNameW(p,0,path,&len) && !_wcsicmp(path,zen);
    CloseHandle(p);
    if (!match) return false;
    wchar_t title[2048]{};
    GetWindowTextW(h,title,ARRAYSIZE(title));
    return !wcsstr(title,L"Private Browsing");
}

// Little Zen hides the entire navigator-toolbox. Only check browser chrome,
// never search the active webpage or enumerate its tabs.
bool full(IUIAutomation* ui, HWND h) {
    Element root, toolbox;
    if (FAILED(ui->ElementFromHandle(h,&root)) || id(root.Get())!=L"main-window") return false;
    ComPtr<IUIAutomationCondition> condition;
    VARIANT v{};
    v.vt = VT_BSTR;
    v.bstrVal = SysAllocString(L"navigator-toolbox");
    HRESULT hr = ui->CreatePropertyCondition(UIA_AutomationIdPropertyId,v,&condition);
    VariantClear(&v);
    if (FAILED(hr)) return false;
    root->FindFirst(TreeScope_Children,condition.Get(),&toolbox);
    return !!toolbox;
}

bool ready(HWND h) {
    if (GetForegroundWindow()!=h) return false;
    for (int k : {VK_CONTROL,VK_MENU,VK_SHIFT,VK_LWIN,VK_RWIN,VK_RETURN})
        if (GetAsyncKeyState(k)&0x8000) return false;
    return true;
}

Element address(IUIAutomation* ui, HWND h, DWORD pid) {
    Element edit;
    if (!ready(h) || FAILED(ui->GetFocusedElement(&edit)) || id(edit.Get())!=L"urlbar-input") return {};
    int owner = 0, type = 0;
    edit->get_CurrentProcessId(&owner);
    edit->get_CurrentControlType(&type);
    if (DWORD(owner)!=pid || (type!=UIA_EditControlTypeId && type!=UIA_ComboBoxControlTypeId)) return {};
    return edit;
}

struct Keys : std::vector<INPUT> {
    void key(WORD vk, WORD scan=0, DWORD flags=0) {
        INPUT i{};
        i.type=INPUT_KEYBOARD;
        i.ki.wVk=vk; i.ki.wScan=scan; i.ki.dwFlags=flags;
        push_back(i);
    }
    void ctrl(WORD vk) {
        key(VK_CONTROL); key(vk); key(vk,0,KEYEVENTF_KEYUP); key(VK_CONTROL,0,KEYEVENTF_KEYUP);
    }
    bool send(HWND h) {
        return ready(h) && SendInput(UINT(size()),data(),sizeof(INPUT))==size();
    }
};


// Match the whole destination, including the case-sensitive path, query and
// fragment. Zen displays escaped spaces literally and may trim the root slash.
wstring canonical(wstring url) {
    size_t start=url.find(L"://");
    if(start==wstring::npos) return url;
    size_t end=url.find_first_of(L"/?#",start+3);
    if(end==wstring::npos) end=url.size();
    for(size_t i=0;i<end;++i) if(url[i]>=L'A' && url[i]<=L'Z') url[i]+=32;
    if(end==url.size() || url[end]!=L'/') url.insert(end,L"/");
    for(size_t i=0;(i=url.find(L"%20",i))!=wstring::npos;++i) url.replace(i,3,L" ");
    return url;
}

Element child(IUIAutomation* ui, IUIAutomationElement* parent, const wchar_t* name) {
    if (!parent) return {};
    VARIANT v{};
    v.vt=VT_BSTR;
    v.bstrVal=SysAllocString(name);
    ComPtr<IUIAutomationCondition> c;
    HRESULT hr=ui->CreatePropertyCondition(UIA_AutomationIdPropertyId,v,&c);
    VariantClear(&v);
    Element out;
    if (SUCCEEDED(hr)) parent->FindFirst(TreeScope_Descendants,c.Get(),&out);
    return out;
}

Element barRoot(IUIAutomation* ui,Element input) {
    ComPtr<IUIAutomationTreeWalker> walker;
    if(FAILED(ui->get_RawViewWalker(&walker))) return {};
    for(int depth=0;depth<5 && input;depth++) {
        if(id(input.Get())==L"urlbar") return input;
        Element parent;
        walker->GetParentElement(input.Get(),&parent);
        input=parent;
    }
    return {};
}

wstring readBar(Element input) {
    ComPtr<IUIAutomationValuePattern> vp;
    if(!input || FAILED(input->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&vp))) || !vp) return {};
    BSTR s=nullptr;
    vp->get_CurrentValue(&s);
    wstring value=s?s:L"";
    SysFreeString(s);
    return value;
}

bool writeBar(HWND h,Element input,const wstring& text) {
    ComPtr<IUIAutomationValuePattern> vp;
    if(!input || FAILED(input->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&vp))) ||
        !vp || !ready(h)) return false;
    BSTR s=SysAllocString(text.c_str());
    if(!s) return false;
    HRESULT hr=vp->SetValue(s);
    SysFreeString(s);
    return SUCCEEDED(hr);
}

bool press(HWND h,WORD vk) {
    Keys k;k.key(vk);k.key(vk,0,KEYEVENTF_KEYUP);
    return k.send(h);
}

// A queued keystroke is not an acknowledgement from Zen. A floating
// bar can swallow Enter during a transition. Retry only the same pending
// action, once, and stop immediately on user input or a change of focus.
bool submit(IUIAutomation* ui, HWND h, DWORD pid, Element input,
            const wstring& expected, const wstring& row = {}) {
    if(expected.empty() || readBar(input)!=expected || !press(h,VK_RETURN)) return false;
    LASTINPUTINFO stamp{sizeof(LASTINPUTINFO)};
    if(!GetLastInputInfo(&stamp)) return true;
    for(int delay : {55,155}) {
        Sleep(delay);
        if(!ready(h) || readBar(input)!=expected) return true;
        Element focused;
        if(FAILED(ui->GetFocusedElement(&focused)) || !focused) return true;
        if(row.empty()) {
            BOOL same=FALSE;
            if(FAILED(ui->CompareElements(input.Get(),focused.Get(),&same)) || !same ||
               !address(ui,h,pid)) return true;
        } else if(id(focused.Get())!=row ||
                  !child(ui,barRoot(ui,input).Get(),L"urlbar-label-switchtab")) return true;
        LASTINPUTINFO now{sizeof(LASTINPUTINFO)};
        if(!GetLastInputInfo(&now) || now.dwTime!=stamp.dwTime) return true;
    }
    press(h,VK_RETURN);
    return true;
}

// Zen may restore its last search in the new-tab popup. Accept that
// placeholder only when the whole value is selected in the floating UI.
// Never treat a normal location field or a partially typed query as empty.
bool restoredSearch(IUIAutomation* ui, Element edit, Element root, const wstring& value) {
    if(value.empty() || !root || child(ui,root.Get(),L"zen-copy-url-button") ||
       child(ui,root.Get(),L"zen-site-data-icon-button")) return false;
    ComPtr<IUIAutomationTextPattern> text;
    ComPtr<IUIAutomationTextRangeArray> ranges;
    ComPtr<IUIAutomationTextRange> selection;
    int count=0;
    if(FAILED(edit->GetCurrentPatternAs(UIA_TextPatternId,IID_PPV_ARGS(&text))) || !text ||
       FAILED(text->GetSelection(&ranges)) || !ranges ||
       FAILED(ranges->get_Length(&count)) || count!=1 ||
       FAILED(ranges->GetElement(0,&selection)) || !selection) return false;
    BSTR selected=nullptr;
    selection->GetText(-1,&selected);
    bool whole=selected && value==selected;
    SysFreeString(selected);
    return whole;
}

Element focusBar(IUIAutomation* ui,HWND h,DWORD pid,WORD vk,bool pendingPopup=false) {
    Keys k;k.ctrl(vk);
    if (!k.send(h)) return {};
    LASTINPUTINFO stamp{sizeof(LASTINPUTINFO)};
    if(pendingPopup && !GetLastInputInfo(&stamp)) return {};
    for(int i=0;i<40 && GetForegroundWindow()==h;++i) {
        // A just-completed tab switch can consume the first Ctrl+L.
        if (vk=='L' && i==11 && !address(ui,h,pid)) k.send(h);
        Sleep(12);
        auto edit=address(ui,h,pid);
        if (!edit) {
            // Ctrl+T toggles an existing new-tab popup closed. Reopen it
            // only for a confirmed pending search that just lost focus.
            if(pendingPopup && i==9 && ready(h)) {
                LASTINPUTINFO now{sizeof(LASTINPUTINFO)};
                if(!GetLastInputInfo(&now) || now.dwTime!=stamp.dwTime) return {};
                if(!k.send(h)) return {};
                pendingPopup=false;
            }
            continue;
        }
        // Opening Zen's floating bar replaces its first accessibility node.
        auto root=barRoot(ui,edit);
        if(!root) continue;
        if(vk=='T') {
            if(child(ui,root.Get(),L"urlbar-search-mode-indicator")) continue;
            auto value=readBar(edit);
            if(!value.empty() && (pendingPopup || i<2 || !restoredSearch(ui,edit,root,value))) continue;
        }
        if (id(edit.Get())==L"urlbar-input") return edit;
    }
    return {};
}

// Zen excludes the active page from its built-in "%" tab search. Verify the
// current address first, then inspect only URL bar suggestions. Never press
// Enter on a title match, a history result, or a partial URL.
bool reuse(IUIAutomation* ui,HWND h,DWORD pid,const wstring& url) {
    auto input=focusBar(ui,h,pid,'L');
    if(!input) return false;
    wstring target=canonical(url);
    auto bar=barRoot(ui,input);
    if(!bar) {
        input=address(ui,h,pid);
        bar=barRoot(ui,input);
        if(!bar) return false;
    }
    if(canonical(readBar(input))==target && !child(ui,bar.Get(),L"urlbar-search-mode-indicator")) {
        press(h,VK_ESCAPE);
        return true;
    }
    if(!writeBar(h,input,L"% "+url)) {
        input=address(ui,h,pid);
        if(!writeBar(h,input,L"% "+url)) return false;
    }
    Element results;
    auto end=GetTickCount64()+175;
    Sleep(38);
    do {
        Sleep(12);
        if (!ready(h)) return false;
        // Zen reparents the URL bar when its floating panel opens.
        if(id(bar.Get())!=L"urlbar") {
            input=address(ui,h,pid);
            bar=barRoot(ui,input);
        }
        if(child(ui,bar.Get(),L"urlbar-search-mode-indicator"))
            results=child(ui,bar.Get(),L"urlbar-results");
    } while(!results && GetTickCount64()<end);
    if(results) {
        ComPtr<IUIAutomationCondition> all;
        ui->CreateTrueCondition(&all);
        ComPtr<IUIAutomationElementArray> rows;
        results->FindAll(TreeScope_Children,all.Get(),&rows);
        int count=0;
        if(rows) rows->get_Length(&count);
        wstring last;
        for(int i=0;i<count && i<10;++i) {
            if(!press(h,VK_DOWN)) return false;
            wstring row;
            for(int wait=0;wait<8;++wait) {
                Sleep(8);
                Element focused;
                ui->GetFocusedElement(&focused);
                row=id(focused.Get());
                if(row.starts_with(L"urlbarView-row-") && row!=last) break;
            }
            if(row==last || !row.starts_with(L"urlbarView-row-")) break;
            last=row;
            if(!child(ui,bar.Get(),L"urlbar-label-switchtab") || canonical(readBar(input))!=target)
                continue;
            Element focused;
            ui->GetFocusedElement(&focused);
            auto selected=readBar(input);
            if(id(focused.Get())==row && ready(h) && canonical(selected)==target)
                return submit(ui,h,pid,input,selected,row);
        }
    }
    // Reset tab search before starting a normal new tab.
    press(h,VK_ESCAPE);
    Sleep(20);
    auto current=address(ui,h,pid);
    // Escape can leave the URL selected after removing only the Tabs filter.
    // Close our search first. Ctrl+T can toggle a still-open popup closed.
    if(current) {
        auto root=barRoot(ui,current);
        auto value=readBar(current);
        if(child(ui,root.Get(),L"urlbar-search-mode-indicator") ||
           (canonical(value)==target && restoredSearch(ui,current,root,value))) {
            press(h,VK_ESCAPE);
            for(int i=0;i<6;++i) {
                Sleep(12);
                auto edit=address(ui,h,pid);
                if(!edit || canonical(readBar(edit))!=target) break;
            }
        }
    }
    return false;
}

bool openTab(IUIAutomation* ui, HWND h, DWORD pid, const wstring& url) {
    if (IsIconic(h)) ShowWindowAsync(h,SW_RESTORE);
    SetForegroundWindow(h);
    for (int i=0;i<50 && (!ready(h)||IsIconic(h));++i) Sleep(10);
    if (!ready(h) || IsIconic(h) || !full(ui,h)) return false;
    if(reuse(ui,h,pid,url)) return true;
    auto prior=address(ui,h,pid);
    auto popup=prior ? barRoot(ui,prior) : Element{};
    bool pending=popup && !child(ui,popup.Get(),L"zen-copy-url-button") &&
        !child(ui,popup.Get(),L"zen-site-data-icon-button") &&
        (child(ui,popup.Get(),L"urlbar-search-mode-indicator") || canonical(readBar(prior))==canonical(url));
    auto input=focusBar(ui,h,pid,'T',pending);
    if (!input) return false;
    const auto restored=readBar(input);
    // Reacquire the live control if Zen replaces it between focus and write.
    // Never issue another Ctrl+T here, or type into a different field.
    int writes=0, nextWrite=0;
    for(int i=0;i<25 && ready(h);++i) {
        input=address(ui,h,pid);
        auto root=barRoot(ui,input);
        if(root && !child(ui,root.Get(),L"urlbar-search-mode-indicator")) {
            auto value=readBar(input);
            if(writes && value==url) {
                if(submit(ui,h,pid,input,url)) return true;
            } else if(!value.empty() && (value!=restored || !restoredSearch(ui,input,root,value))) {
                return false;
            } else if(writes<2 && i>=nextWrite) {
                writeBar(h,input,url);
                ++writes;
                nextWrite=i+5;
            }
        }
        Sleep(10);
    }
    return false;
}

bool route(const wstring& url, bool& foundWindow) {
    ComPtr<IUIAutomation> ui;
    if (FAILED(CoCreateInstance(CLSID_CUIAutomation,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&ui)))) return false;
    for (int pass=0;pass<3;pass++) {
        bool found=false;
        for (HWND h=nullptr; (h=FindWindowExW(nullptr,h,L"MozillaWindowClass",nullptr)); ) {
            DWORD pid=0;
            if (!isZen(h,pid)) continue;
            found=true;
            if (full(ui.Get(),h)) {
                foundWindow=true;
                return url==L"--check" || openTab(ui.Get(),h,pid,url);
            }
        }
        if (!found) break;
        Sleep(50);
    }
    return false;
}

int WINAPI wWinMain(HINSTANCE,HINSTANCE,PWSTR,int) {
    int n=0;
    LPWSTR* args=CommandLineToArgvW(GetCommandLineW(),&n);
    wstring url = n==2 ? args[1] : L"";
    LocalFree(args);
    bool check=url==L"--check";
    if (!check) {
        if (url.size()>2048 || (url.find(L"https://")!=0 && url.find(L"http://")!=0)
            || url.find_first_of(L"\"\\<>")!=url.npos) return 2;
        for (auto c:url) if (iswspace(c)||iswcntrl(c)) return 2;
    }
    // Serialize simultaneous launches to let Zen register the first tab before another lookup.
    HANDLE lock=CreateMutexW(nullptr,FALSE,L"Local\\WinJump.Zen.NewTab");
    bool busy=!check && lock && WaitForSingleObject(lock,2500)==WAIT_TIMEOUT;
    bool ok=false, foundWindow=false;
    if (!busy && SUCCEEDED(CoInitializeEx(nullptr,COINIT_MULTITHREADED))) {
        ok=route(url,foundWindow);
        CoUninitialize();
    }
    if (lock) {
        if (!check && !busy) ReleaseMutex(lock);
        CloseHandle(lock);
    }
    if (ok) return 0;
    if (check) return 1;
    // A busy helper or transient input failure does not mean Zen is closed.
    if (foundWindow || busy) return 4;
    wstring cmd=L"--new-window \""+url+L"\"";
    if (INT_PTR(ShellExecuteW(nullptr,L"open",zen,cmd.c_str(),nullptr,SW_SHOWNORMAL))<=32) {
        MessageBoxW(nullptr,L"Could not start Zen Browser.",L"WinJump",MB_ICONERROR);
        return 3;
    }
    return 10;
}
