#define NOMINMAX
#include <windows.h>
#include <shlobj.h>
#include <psapi.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.ApplicationModel.DataTransfer.h>
#include <algorithm>
#include <string>
#include <vector>
#include <memory>
#include <thread>
#include <mutex>
#include <atomic>
#include <map>
#include <queue>
#include <set>
#include <cmath>
#include <cwctype>
using namespace std;
using S=wstring;
#define API extern "C" __declspec(dllexport)
S lower(S s){for(auto& c:s)c=towlower(c);return s;}
unsigned mask(const S&s){
    unsigned bits=0;
    for(auto c:s)if(c>=L'a'&&c<=L'z')bits|=1u<<(c-L'a');
    return bits;
}
struct Item {S title,path,folded,initials; wchar_t type; unsigned bits;};
using List=vector<Item>;
atomic<shared_ptr<List>> catalog{make_shared<List>()};
atomic<bool> indexing=false;
atomic<ULONGLONG> updated=0;
S initials(const S&s){
    S a; wchar_t prev=0;
    for(auto c:s){if(iswalnum(c)&&(!iswalnum(prev)||(iswlower(prev)&&iswupper(c))))a+=towlower(c);prev=c;}
    return a;
}
void add(List&v,S name,S path,wchar_t type){
    if(name.empty()||name.find_first_of(L"\r\n\t")!=S::npos||path.find_first_of(L"\r\n\t")!=S::npos)return;
    auto folded=lower(name);
    v.push_back({name,path,folded,initials(name),type,mask(folded)});
}
void scan(List&v,const S&base,int depth,bool programs){
    if(depth<0||v.size()>=30000||base.size()>255)return;
    WIN32_FIND_DATAW e{};
    auto h=FindFirstFileExW((base+L"\\*").c_str(),FindExInfoBasic,&e,FindExSearchNameMatch,nullptr,FIND_FIRST_EX_LARGE_FETCH);
    if(h==INVALID_HANDLE_VALUE)return;
    do {
        if(e.dwFileAttributes&(FILE_ATTRIBUTE_HIDDEN|FILE_ATTRIBUTE_SYSTEM|FILE_ATTRIBUTE_REPARSE_POINT|FILE_ATTRIBUTE_OFFLINE))continue;
        S name=e.cFileName;
        if(name.empty()||name.front()==L'.')continue;
        S path=base+L"\\"+name, folded=lower(name);
        if(e.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY){
            if(folded==L"node_modules"||folded==L"target"||folded==L"__pycache__"||folded==L"venv"||folded==L"vendor"||folded==L"startup")continue;
            if(!programs)add(v,name,path,L'D');
            scan(v,path,depth-1,programs);
        }else if(programs){
            if(folded.ends_with(L".lnk")&&folded.find(L"uninstall")==S::npos&&folded!=L"winjump.lnk")add(v,name.substr(0,name.size()-4),path,L'A');
        }else add(v,name,path,L'F');
    }while(v.size()<30000&&FindNextFileW(h,&e));
    FindClose(h);
}
void build(){
    SetThreadPriority(GetCurrentThread(),THREAD_PRIORITY_BELOW_NORMAL);
    try{
        auto v=make_shared<List>();
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        for(auto id:{&FOLDERID_Programs,&FOLDERID_CommonPrograms,&FOLDERID_Desktop,&FOLDERID_Downloads,&FOLDERID_Documents,&FOLDERID_Pictures,&FOLDERID_Music,&FOLDERID_Videos,&FOLDERID_Profile}){
            PWSTR ptr=nullptr;
            if(FAILED(SHGetKnownFolderPath(*id,KF_FLAG_DONT_VERIFY,nullptr,&ptr)))continue;
            S path(ptr);CoTaskMemFree(ptr);
            if(id==&FOLDERID_Profile)path+=L"\\Scripts";
            if(path.size()<3||path[1]!=L':'||GetDriveTypeW(path.substr(0,3).c_str())!=DRIVE_FIXED)continue;
            scan(*v,path,8,id==&FOLDERID_Programs||id==&FOLDERID_CommonPrograms);
        }
        catalog.store(v);
        auto apps=make_shared<List>(*v);
        winrt::com_ptr<IShellItem> folder;
        winrt::com_ptr<IEnumShellItems> seq;
        if(SUCCEEDED(SHGetKnownFolderItem(FOLDERID_AppsFolder,KF_FLAG_DEFAULT,nullptr,__uuidof(IShellItem),folder.put_void()))&&
           SUCCEEDED(folder->BindToHandler(nullptr,BHID_EnumItems,__uuidof(IEnumShellItems),seq.put_void()))){
            winrt::com_ptr<IShellItem> it;
            while(seq->Next(1,it.put(),nullptr)==S_OK){
                PWSTR name=nullptr,path=nullptr;
                if(SUCCEEDED(it->GetDisplayName(SIGDN_NORMALDISPLAY,&name))&&SUCCEEDED(it->GetDisplayName(SIGDN_PARENTRELATIVEPARSING,&path))){
                    if(wcschr(path,L'!'))add(*apps,wcscmp(name,L"Terminal")?name:L"Windows Terminal",S(L"shell:AppsFolder\\")+path,L'A');
                }
                CoTaskMemFree(name);CoTaskMemFree(path);it=nullptr;
            }
        }
        catalog.store(apps);
    }catch(...){}
    updated=GetTickCount64();indexing=false;
}
API int Index(int force){
    if((force||!updated||GetTickCount64()-updated>300000)&&!indexing.exchange(true)){
        try{thread(build).detach();}catch(...){indexing=false;}
    }
    return int(catalog.load()->size());
}
int score(const S& text,const S& q,const S& init){
    if(text==q)return 1200;
    if(init==q)return 1060;
    auto pos=text.find(q);
    if(pos==0)return 1000;
    if(pos!=S::npos)return (!iswalnum(text[pos-1])?940:830)-int(min<size_t>(pos,80));
    if(q.size()<2||q.size()>48)return 0;
    int last=-1,points=500;
    for(auto c:q){
        if(c==L' ')continue;
        size_t i=text.find(c,last+1);
        if(i==S::npos)return 0;
        if(!i||!iswalnum(text[i-1]))points+=20;
        if(int(i)==last+1)points+=12;
        points-=min(16,int(i)-last-1);last=int(i);
    }
    return min(730,max(1,points));
}
struct Calc {
    const wchar_t* p;
    bool take(wchar_t c){while(iswspace(*p))++p;if(*p!=c)return false;++p;return true;}
    double term(){
        if(take(L'-'))return -term();
        if(take(L'+'))return term();
        double value;
        if(take(L'(')){value=expr();if(!take(L')'))throw 1;}
        else{wchar_t* end=nullptr;value=wcstod(p,&end);if(end==p)throw 1;p=end;}
        if(take(L'%'))value/=100;
        if(take(L'^'))value=pow(value,term());
        return value;
    }
    double mul(){
        double x=term();
        for(;;){if(take(L'*'))x*=term();else if(take(L'/')){double y=term();if(!y)throw 1;x/=y;}else return x;}
    }
    double expr(){
        double x=mul();
        for(;;){if(take(L'+'))x+=mul();else if(take(L'-'))x-=mul();else return x;}
    }
};
S calc(const S&q){
    if(q.size()>200||q.find_first_of(L"=+-*/^%")==S::npos||q.find_first_not_of(L"=0123456789. +-*/^%()")!=S::npos)return {};
    try{
        Calc c{q.c_str()+(q.front()==L'=')};double v=c.expr();
        if(*c.p||!isfinite(v))return {};
        wchar_t buf[64];swprintf_s(buf,L"%.14g",v);return buf;
    }catch(...){return {};}
}
thread_local S answer;
API const wchar_t* FindItems(const wchar_t* query,const wchar_t* extra,int useFiles){
    answer.clear();
    try{
        auto all=catalog.load();
        S q=lower(query), others=extra;
        if(useFiles){
            auto result=calc(q);
            if(!result.empty()){answer=L"C\t"+result+L"\t=\n";return answer.c_str();}
        }
        vector<pair<int,S>> matches;
        size_t offset=0;int n=0;
        while(offset<others.size()){
            size_t end=others.find(L'\n',offset);
            if(end==S::npos)end=others.size();
            S row=others.substr(offset,end-offset);offset=end+1;n++;
            auto bar=row.find(L'\t');S title=row.substr(0,bar);
            int rank=score(lower(title),q,initials(title));
            if(bar!=S::npos){
                S tags=lower(row.substr(bar+1));
                rank=max(rank,score(tags,q,L"")-70);
                if(!q.empty()&&(L" "+tags+L" ").find(L" "+q+L" ")!=S::npos)
                    rank=max(rank,1100);
            }
            if(rank>0)matches.emplace_back(rank+20,L"I\t"+to_wstring(n)+L"\t-");
        }
        if(useFiles){
            using Hit=pair<int,int>;
            priority_queue<Hit,vector<Hit>,greater<Hit>> best;
            int ix=0; auto needed=mask(q);
            for(auto& f:*all){
                ++ix;
                if((needed&f.bits)!=needed)continue;
                if(q.size()==1 && (f.folded.empty()||f.folded[0]!=q[0]))continue;
                int rank=score(f.folded,q,f.initials);
                if(!rank)continue;
                rank+=(f.type==L'A'?35:f.type==L'D'?-12:-35);
                if(best.size()>=48){
                    if(rank<=best.top().first)continue;
                    best.pop();
                }
                best.emplace(rank,-ix);
            }
            vector<Hit> hits;
            while(!best.empty()){hits.push_back(best.top());best.pop();}
            for(auto i=hits.rbegin();i!=hits.rend();++i){
                auto&f=(*all)[-i->second-1];
                matches.emplace_back(i->first,S(1,f.type)+L"\t"+f.title+L"\t"+f.path);
            }
        }
        stable_sort(matches.begin(),matches.end(),[](auto&a,auto&b){return a.first>b.first;});
        set<S> seen;
        int emitted=0;
        for(auto& pair:matches){
            auto&s=pair.second;
            if(s[0]==L'A'&&!seen.insert(lower(s.substr(2,s.find(L'\t',2)-2))).second)continue;
            answer+=s+L"\n";
            if(++emitted>=40)break;
        }
    }catch(...){answer.clear();}
    return answer.c_str();
}
mutex dataLock;
atomic<int> generation=0;
atomic<bool> metricsBusy=false;
vector<S> clips;
S summaries,metrics;
API void ClearHistoryView(){
    lock_guard hold(dataLock);++generation;
    for(auto&s:clips)SecureZeroMemory(s.data(),s.size()*2);
    clips.clear();SecureZeroMemory(summaries.data(),summaries.size()*2);summaries.clear();
}
void readHistory(int id){
    using namespace winrt::Windows::ApplicationModel::DataTransfer;
    vector<S> values;
    S display;
    try{
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        auto info=Clipboard::GetHistoryItemsAsync().get();
        if(info.Status()!=ClipboardHistoryItemsResultStatus::Success)display=L"!History unavailable. Open Windows clipboard with Win + V.";
        else for(auto it:info.Items()){
            if(generation!=id)return;
            try{
                auto view=it.Content();
                if(!view.Contains(StandardDataFormats::Text()))continue;
                auto txt=view.GetTextAsync().get();
                if(txt.empty()||txt.size()>1048576)continue;
                S value(txt);
                S label=value.substr(0,2048);
                for(auto&c:label)if(c<32)c=L' ';
                display+=label+L"\n";
                values.push_back(move(value));
            }catch(...){}
        }
    }catch(...){display=L"!Open clipboard history with Win + V.";}
    lock_guard hold(dataLock);
    if(id!=generation)return;
    clips=move(values);summaries=display.empty()?L"!No text in Windows clipboard history.":move(display);
}
API void History(){ClearHistoryView();try{thread(readHistory,generation.load()).detach();}catch(...){}}
API const wchar_t* Data(int kind){
    lock_guard hold(dataLock);
    if(kind<0)return metrics.c_str();
    if(!kind)return summaries.c_str();
    return kind<=int(clips.size())?clips[kind-1].c_str():L"";
}
using U=unsigned long long;
U ticks(FILETIME t){return U(t.dwHighDateTime)<<32 | t.dwLowDateTime;}
void samplePC(){
    static U prev=0,prevIdle=0;
    static map<DWORD,U> last;
    try{
        FILETIME idle,kern,user;
        GetSystemTimes(&idle,&kern,&user);
        U now=ticks(kern)+ticks(user),dt=now-prev;
        int cpu=prev&&dt?int(100.-100.*(ticks(idle)-prevIdle)/dt+0.5):-1;
        prev=now;prevIdle=ticks(idle);
        MEMORYSTATUSEX m{sizeof(m)};GlobalMemoryStatusEx(&m);
        ULARGE_INTEGER disk{},space{};GetDiskFreeSpaceExW(L"C:\\",nullptr,&disk,&space);
        wchar_t buf[300];const double GB=1073741824.;
        swprintf_s(buf,L"CPU usage\t%s\nMemory   %.1f of %.1f GB\t%lu%% used\nC: drive   %.0f GB free\t%.0f GB total\n",
          cpu<0?L"Sampling…":(to_wstring(cpu)+L"%").c_str(),(m.ullTotalPhys-m.ullAvailPhys)/GB,m.ullTotalPhys/GB,m.dwMemoryLoad,space.QuadPart/GB,disk.QuadPart/GB);
        S rows=buf;
        DWORD pids[4096],bytes=0;
        K32EnumProcesses(pids,sizeof(pids),&bytes);
        struct App{S name;double load,mb;};
        vector<App> apps;
        map<DWORD,U> next;
        for(DWORD i=0;i<bytes/4;i++){
            auto id=pids[i];
            auto h=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,id);
            if(!h)continue;
            FILETIME born,exit;
            wchar_t path[1024];DWORD size=1024;
            PROCESS_MEMORY_COUNTERS pm{};
            bool ok=GetProcessTimes(h,&born,&exit,&kern,&user)&&QueryFullProcessImageNameW(h,0,path,&size);
            K32GetProcessMemoryInfo(h,&pm,sizeof(pm));CloseHandle(h);
            if(!ok)continue;
            U work=ticks(kern)+ticks(user);
            double load=last.count(id)&&work>=last[id]&&dt?100.*(work-last[id])/dt:0;
            next[id]=work;
            S pathName(path);
            apps.push_back({pathName.substr(pathName.rfind(L'\\')+1)+L"  ·  "+to_wstring(id),load,pm.WorkingSetSize/1048576.});
        }
        last.swap(next);
        auto top=[&](bool byCpu){
            sort(apps.begin(),apps.end(),[=](auto&a,auto&b){return byCpu?a.load>b.load:a.mb>b.mb;});
            int shown=0;
            for(auto&a:apps){
                if(byCpu&&a.load<0.05)break;
                swprintf_s(buf,byCpu?L"\tCPU   %.1f%%\n":L"\tRAM   %.0f MB\n",byCpu?a.load:a.mb);
                rows+=a.name+buf;if(++shown==3)break;
            }
        };
        top(true);top(false);
        lock_guard hold(dataLock);metrics=move(rows);
    }catch(...){}
    metricsBusy=false;
}
API void MonitorNow(){
    if(!metricsBusy.exchange(true)){
        {lock_guard hold(dataLock);metrics.clear();}
        try{thread(samplePC).detach();}catch(...){metricsBusy=false;}
    }
}
