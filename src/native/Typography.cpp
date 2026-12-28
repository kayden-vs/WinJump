#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <commctrl.h>
#include <dwrite_3.h>
#include <wrl/client.h>
#include <array>
#include <string>
#include <algorithm>
#include <cmath>
#include <memory>
#pragma comment(lib,"dwrite.lib")
#pragma comment(lib,"comctl32.lib")
#pragma comment(lib,"user32.lib")
#pragma comment(lib,"gdi32.lib")
using Microsoft::WRL::ComPtr;
namespace {
enum Role {Title,Detail,Body,Header,More,Hint,Empty,Query,Count};
struct Renderer : IDWriteTextRenderer {
    ComPtr<IDWriteFactory5> factory;
    ComPtr<IDWriteFontCollection1> fonts;
    ComPtr<IDWriteBitmapRenderTarget1> target;
    ComPtr<IDWriteRenderingParams2> params;
    std::array<ComPtr<IDWriteTextFormat>, Count> formats;
    COLORREF ink{};
    HWND edit=nullptr;
    float scale=1;
    // DirectWrite invokes the renderer synchronously. Its lifetime is owned by the UI thread.
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,void** out) override {
        if(!out)return E_POINTER;
        *out=nullptr;
        if(iid!=__uuidof(IUnknown) && iid!=__uuidof(IDWritePixelSnapping) &&
           iid!=__uuidof(IDWriteTextRenderer))return E_NOINTERFACE;
        *out=static_cast<IDWriteTextRenderer*>(this);
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override{return 2;}
    ULONG STDMETHODCALLTYPE Release() override{return 1;}
    HRESULT STDMETHODCALLTYPE IsPixelSnappingDisabled(void*,BOOL* v) override {*v=FALSE;return S_OK;}
    HRESULT STDMETHODCALLTYPE GetCurrentTransform(void*,DWRITE_MATRIX* m) override{
        *m={1,0,0,1,0,0};return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPixelsPerDip(void*,FLOAT* v) override {*v=1;return S_OK;}
    HRESULT STDMETHODCALLTYPE DrawGlyphRun(void*,FLOAT x,FLOAT y,DWRITE_MEASURING_MODE mode,
        DWRITE_GLYPH_RUN const* glyphs,DWRITE_GLYPH_RUN_DESCRIPTION const* desc,IUnknown*) override {
        if(edit && desc && desc->stringLength==glyphs->glyphCount && glyphs->glyphCount<=160){
            auto run=*glyphs;
            float advances[160]{};
            auto pos=[this](UINT32 i) {return short(LOWORD(SendMessageW(edit,EM_POSFROMCHAR,i,0)));};
            int initial=pos(desc->textPosition),previous=initial;
            for(UINT32 i=0;i<run.glyphCount;i++) {
                int next=pos(desc->textPosition+i+1);
                advances[i]=next>previous?float(next-previous):glyphs->glyphAdvances[i];
                previous=next;
            }
            run.glyphAdvances=advances;
            return target->DrawGlyphRun(float(initial-pos(0)),y,mode,&run,params.Get(),ink,nullptr);
        }
        return target->DrawGlyphRun(x,y,mode,glyphs,params.Get(),ink,nullptr);
    }
    HRESULT STDMETHODCALLTYPE DrawUnderline(void*,FLOAT,FLOAT,DWRITE_UNDERLINE const*,IUnknown*) override {return S_OK;}
    HRESULT STDMETHODCALLTYPE DrawStrikethrough(void*,FLOAT,FLOAT,DWRITE_STRIKETHROUGH const*,IUnknown*) override {return S_OK;}
    HRESULT STDMETHODCALLTYPE DrawInlineObject(void* ctx,FLOAT x,FLOAT y,IDWriteInlineObject* obj,BOOL side,BOOL rtl,IUnknown* effect) override {
        return obj->Draw(ctx,this,x,y,side,rtl,effect);
    }
    static void check(HRESULT hr){if(FAILED(hr))throw hr;}
    void init(const wchar_t* root,int dpi){
        scale=dpi/96.f;
        check(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED,__uuidof(IDWriteFactory5),
            reinterpret_cast<IUnknown**>(factory.GetAddressOf())));
        ComPtr<IDWriteFontSetBuilder1> builder;
        check(factory->CreateFontSetBuilder(&builder));
        for(auto name:{L"Inter-Regular.ttf",L"Inter-Medium.ttf",L"InterDisplay-Medium.ttf"}){
            ComPtr<IDWriteFontFile> file;
            check(factory->CreateFontFileReference((std::wstring(root)+L"\\"+name).c_str(),nullptr,&file));
            check(builder->AddFontFile(file.Get()));
        }
        ComPtr<IDWriteFontSet> set;
        check(builder->CreateFontSet(&set));
        check(factory->CreateFontCollectionFromFontSet(set.Get(),&fonts));
        ComPtr<IDWriteGdiInterop> interop;
        ComPtr<IDWriteBitmapRenderTarget> base;
        check(factory->GetGdiInterop(&interop));
        check(interop->CreateBitmapRenderTarget(nullptr,UINT(672*scale+1),UINT(90*scale+1),&base));
        check(base.As(&target));
        check(target->SetPixelsPerDip(1.f));
        check(target->SetTextAntialiasMode(DWRITE_TEXT_ANTIALIAS_MODE_GRAYSCALE));
        check(static_cast<IDWriteFactory2*>(factory.Get())->CreateCustomRenderingParams(1.8f,0.5f,0.5f,0.f,DWRITE_PIXEL_GEOMETRY_FLAT,
            DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC,DWRITE_GRID_FIT_MODE_DISABLED,&params));
        const float sizes[]={15.3f,13.7f,14.8f,14.4f,14.4f,26.4f,14.4f,26.4f};
        for(int i=0;i<Count;i++){
            const bool display=i==Hint||i==Query;
            const bool medium=display||i==Title||i==Header||i==More;
            auto& fmt=formats[i];
            check(factory->CreateTextFormat(display?L"Inter Display":L"Inter",fonts.Get(),
                medium?DWRITE_FONT_WEIGHT_MEDIUM:DWRITE_FONT_WEIGHT_NORMAL,
                DWRITE_FONT_STYLE_NORMAL,DWRITE_FONT_STRETCH_NORMAL,sizes[i]*scale,L"en-us",&fmt));
            check(fmt->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP));
            check(fmt->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER));
            if(!display){
                DWRITE_TRIMMING trim{DWRITE_TRIMMING_GRANULARITY_CHARACTER,0,0};
                ComPtr<IDWriteInlineObject> mark;
                check(factory->CreateEllipsisTrimmingSign(fmt.Get(),&mark));
                check(fmt->SetTrimming(&trim,mark.Get()));
            }
        }
    }
    bool draw(HDC dc,const wchar_t* text,int role,RECT rect,int align,unsigned rgb,bool fill=false,HWND query=nullptr){
        int w=rect.right-rect.left,h=rect.bottom-rect.top;
        if(role<0||role>=Count||!dc||!text||w<1||h<1||w>672*scale+1||h>90*scale+1)return false;
        ComPtr<IDWriteTextLayout> layout;
        if(FAILED(factory->CreateTextLayout(text,UINT32(wcslen(text)),formats[role].Get(),
                                          role==Query?4096.f:float(w),float(h),&layout)))return false;
        if(align)layout->SetTextAlignment(align==2?DWRITE_TEXT_ALIGNMENT_TRAILING:DWRITE_TEXT_ALIGNMENT_CENTER);
        HDC dst=target->GetMemoryDC();
        if(fill){
            RECT box{0,0,w,h};
            SetDCBrushColor(dst,RGB(34,36,49));
            FillRect(dst,&box,(HBRUSH)GetStockObject(DC_BRUSH));
        }else if(!BitBlt(dst,0,0,w,h,dc,rect.left,rect.top,SRCCOPY))return false;
        ink=RGB((rgb>>16)&255,(rgb>>8)&255,rgb&255);
        edit=query;
        HRESULT status=layout->Draw(nullptr,this,0,0);
        edit=nullptr;
        if(FAILED(status))return false;
        return !!BitBlt(dc,rect.left,rect.top,w,h,dst,0,0,SRCCOPY);
    }
};
static Renderer* renderer=nullptr;

// Keep the system Edit in charge of navigation, caret, IME, selection and scrolling.
// The short unselected query is shaped by DirectWrite against native edit positions.
bool paintEdit(HWND hwnd,HDC dc,const RECT& rect) noexcept {
    const int length=GetWindowTextLengthW(hwnd);
    if(length<=0 || length>160 || SendMessageW(hwnd,EM_GETFIRSTVISIBLELINE,0,0)!=0)return false;
    DWORD start=0,end=0;
    SendMessageW(hwnd,EM_GETSEL,reinterpret_cast<WPARAM>(&start),reinterpret_cast<LPARAM>(&end));
    if(start!=end)return false;
    wchar_t text[161]{};
    if(GetWindowTextW(hwnd,text,161)!=length)return false;
    // Leave bidi, combining marks and complex scripts to the system text services.
    for(int i=0;i<length;i++) if(text[i]<32 || text[i]>0x024F)return false;
    RECT area{};
    SendMessageW(hwnd,EM_GETRECT,0,reinterpret_cast<LPARAM>(&area));
    int x=short(LOWORD(SendMessageW(hwnd,EM_POSFROMCHAR,0,0)));
    if(x<area.left||area.bottom<=area.top || area.right<=area.left)return false;
    int last=short(LOWORD(SendMessageW(hwnd,EM_POSFROMCHAR,length-1,0)));
    if(last<0 || last>=area.right-1)return false;
    area.left=x;
    area.right=std::min(area.right,rect.right);
    return renderer->draw(dc,text,Query,area,0,0xFFFFFF,true,hwnd);
}
LRESULT CALLBACK editProc(HWND hwnd,UINT msg,WPARAM wp,LPARAM lp,UINT_PTR id,DWORD_PTR composing) {
    if(msg==WM_NCDESTROY)RemoveWindowSubclass(hwnd,editProc,id);
    if(msg==WM_IME_STARTCOMPOSITION || msg==WM_IME_ENDCOMPOSITION)
        SetWindowSubclass(hwnd,editProc,id,msg==WM_IME_STARTCOMPOSITION);
    if(msg==WM_PAINT && renderer && !composing){
        // Let the Edit service its own invalid region and caret first.
        LRESULT result=DefSubclassProc(hwnd,msg,wp,lp);
        if(!IsWindow(hwnd)||GetWindowTextLengthW(hwnd)==0)return result;
        RECT rect{}; GetClientRect(hwnd,&rect);
        const bool hidden=GetFocus()==hwnd && HideCaret(hwnd);
        HDC dc=GetDC(hwnd);
        if(dc){paintEdit(hwnd,dc,rect);ReleaseDC(hwnd,dc);}
        if(hidden)ShowCaret(hwnd);
        return result;
    }
    auto result=DefSubclassProc(hwnd,msg,wp,lp);
    switch(msg){
        case WM_SETTEXT: case WM_KEYDOWN: case WM_CHAR: case WM_CUT: case WM_PASTE:
        case WM_CLEAR: case WM_UNDO: case EM_REPLACESEL: case EM_SETSEL:
        case WM_IME_ENDCOMPOSITION: case WM_LBUTTONDOWN: case WM_LBUTTONUP:
        case WM_SETFOCUS: case WM_KILLFOCUS: case WM_SIZE:
            if(IsWindow(hwnd)) InvalidateRect(hwnd,nullptr,FALSE);
    }
    return result;
}

LRESULT CALLBACK labelProc(HWND hwnd,UINT message,WPARAM w,LPARAM l,UINT_PTR id,DWORD_PTR role){
    if(message==WM_NCDESTROY)RemoveWindowSubclass(hwnd,labelProc,id);
    if(renderer && message==WM_PAINT){
        wchar_t text[1024]{};
        GetWindowTextW(hwnd,text,1024);
        RECT rect{}; GetClientRect(hwnd,&rect);
        PAINTSTRUCT ps{};
        HDC dc=BeginPaint(hwnd,&ps);
        bool ok=renderer->draw(dc,text,int(role),rect,role==More?2:role==Empty?1:0,
            role==Hint?0xD8DBE4:0xE7EAF4,true);
        EndPaint(hwnd,&ps);
        if(!ok){RemoveWindowSubclass(hwnd,labelProc,id);InvalidateRect(hwnd,nullptr,TRUE);}
        return 0;
    }
    return DefSubclassProc(hwnd,message,w,l);
}
}
extern "C" __declspec(dllexport) int InitType(const wchar_t* folder,int dpi) noexcept {
    try{
        auto r=std::make_unique<Renderer>();
        r->init(folder,dpi);
        renderer=r.release();
        return 1;
    }catch(HRESULT error){return error;}catch(...){return 0;}
}
extern "C" __declspec(dllexport) int InkType(HDC dc,const wchar_t* text,int role,const RECT* box,int align,unsigned rgb) noexcept {
    return renderer && renderer->draw(dc,text,role,*box,align,rgb);
}
extern "C" __declspec(dllexport) int LabelType(HWND h,int role) noexcept {
    if(role==Query)return renderer && SetWindowSubclass(h,editProc,2,0);
    return renderer && SetWindowSubclass(h,labelProc,1,role);
}
extern "C" __declspec(dllexport) void CloseType() noexcept {
    delete renderer; renderer=nullptr;
}
