#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <dwmapi.h>
#include <unknwn.h>
#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.System.h>
#include <winrt/Windows.UI.Composition.h>
#include <winrt/Windows.UI.Composition.Desktop.h>
#include <windows.ui.composition.interop.h>
#include <DispatcherQueue.h>
#include <memory>
#pragma comment(lib,"dwmapi.lib")
#pragma comment(lib,"windowsapp.lib")
#pragma comment(lib,"coremessaging.lib")

namespace wc=winrt::Windows::UI::Composition;
namespace ws=winrt::Windows::System;
namespace wd=ABI::Windows::UI::Composition::Desktop;
#include <winrt/Windows.Graphics.Effects.h>
#include <windows.graphics.effects.interop.h>
#include <d2d1effects.h>
#pragma comment(lib,"dxguid.lib")
namespace wg=winrt::Windows::Graphics::Effects;
namespace ag=ABI::Windows::Graphics::Effects;
struct SoftFocus :winrt::implements<SoftFocus,wg::IGraphicsEffect,wg::IGraphicsEffectSource,ag::IGraphicsEffectD2D1Interop>{
    wc::CompositionEffectSourceParameter source{L"desktop"};
    winrt::hstring label{L"SoftFocus"};
    winrt::hstring Name() const {return label;}
    void Name(winrt::hstring const& value){label=value;}
    HRESULT __stdcall GetEffectId(GUID* id) noexcept override {
        *id=CLSID_D2D1GaussianBlur;
        return S_OK;
    }
    HRESULT __stdcall GetSourceCount(UINT* count) noexcept override {*count=1;return S_OK;}
    HRESULT __stdcall GetSource(UINT i,ag::IGraphicsEffectSource** out) noexcept override{
        if(i)return E_INVALIDARG;
        return winrt::get_unknown(source)->QueryInterface(__uuidof(ag::IGraphicsEffectSource),reinterpret_cast<void**>(out));
    }
    HRESULT __stdcall GetNamedPropertyMapping(LPCWSTR,UINT*,ag::GRAPHICS_EFFECT_PROPERTY_MAPPING*) noexcept override{return E_INVALIDARG;}
    HRESULT __stdcall GetPropertyCount(UINT* count) noexcept override{*count=3;return S_OK;}
    HRESULT __stdcall GetProperty(UINT i, ABI::Windows::Foundation::IPropertyValue** out) noexcept override{
        using winrt::Windows::Foundation::PropertyValue;
        try {
            if(i>=3)return E_INVALIDARG;
            auto val=i==0?PropertyValue::CreateSingle(23.f):
                PropertyValue::CreateUInt32(i==1?UINT(D2D1_GAUSSIANBLUR_OPTIMIZATION_SPEED):UINT(D2D1_BORDER_MODE_HARD));
            return winrt::get_unknown(val)->QueryInterface(__uuidof(ABI::Windows::Foundation::IPropertyValue),reinterpret_cast<void**>(out));
        }catch(...){return winrt::to_hresult();}
    }
};

struct Frost {
    bool enhanced=false;
    ws::DispatcherQueueController queue{nullptr};
    wc::Compositor comp{nullptr};
    wc::Desktop::DesktopWindowTarget target{nullptr};
    wc::SpriteVisual layer{nullptr};
    wc::CompositionRoundedRectangleGeometry shape{nullptr};
    void attach(HWND hwnd) {
        using winrt::check_hresult;
        BOOL yes=TRUE;
        check_hresult(DwmSetWindowAttribute(hwnd,DWMWA_USE_HOSTBACKDROPBRUSH,&yes,sizeof yes));
        if(!ws::DispatcherQueue::GetForCurrentThread()){
            DispatcherQueueOptions opt{sizeof(DispatcherQueueOptions),DQTYPE_THREAD_CURRENT,DQTAT_COM_STA};
            check_hresult(CreateDispatcherQueueController(opt,
                reinterpret_cast<PDISPATCHERQUEUECONTROLLER*>(winrt::put_abi(queue))));
        }
        comp=wc::Compositor();
        auto desktop=comp.as<wd::ICompositorDesktopInterop>();
        check_hresult(desktop->CreateDesktopWindowTarget(hwnd, TRUE,
            reinterpret_cast<wd::IDesktopWindowTarget**>(winrt::put_abi(target))));
        layer=comp.CreateSpriteVisual();
        shape=comp.CreateRoundedRectangleGeometry();
        layer.Clip(comp.CreateGeometricClip(shape));
        auto backdrop=comp.CreateHostBackdropBrush();
        try{
            auto brush=comp.CreateEffectFactory(winrt::make<SoftFocus>()).CreateBrush();
            brush.SetSourceParameter(L"desktop",backdrop);
            layer.Brush(brush);
            enhanced=true;
        }catch(...){layer.Brush(backdrop);}
        target.Root(layer);
    }
    void size(int w,int h,int diameter) {
        float r=diameter*.5f;
        shape.Size({float(w),float(h)});
        shape.CornerRadius({r,r});
        layer.Size({float(w),float(h)});
    }
};
static Frost *active=nullptr;
extern "C" __declspec(dllexport) int StartFrost(HWND host) noexcept {
    try{
        auto state=std::make_unique<Frost>();
        state->attach(host);
        active=state.release();
        return active->enhanced?2:1;
    }catch(...){return winrt::to_hresult();}
}
extern "C" __declspec(dllexport) int ResizeFrost(int w,int h,int diameter) noexcept {
    if(!active)return 0;
    try{ active->size(w,h,diameter);return 1; }catch(...){return 0;}
}
extern "C" __declspec(dllexport) void StopFrost() noexcept {
    delete active;
    active=nullptr;
}

bool usingFrost() noexcept {return active!=nullptr;}
