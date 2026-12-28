#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <map>
bool usingFrost() noexcept;
// Premultiplied, cached per-height frames. No desktop readback.
namespace {
struct Frame {
    HBITMAP bmp{};
    int w=0,h=0;
    ~Frame(){if(bmp) DeleteObject(bmp);}
};
std::map<int,Frame> frames;
double sat(double t){return std::clamp(t,0.,1.);}
unsigned channel(double t){return unsigned(255*sat(t)+0.5);}
void render(Frame& out,int w,int h,int pad,int radius){
    int W=out.w=w+2*pad,H=out.h=h+2*pad;
    BITMAPINFO b{};
    b.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
    b.bmiHeader.biWidth=W;b.bmiHeader.biHeight=-H;
    b.bmiHeader.biPlanes=1;b.bmiHeader.biBitCount=32;
    uint32_t* mem=nullptr;
    out.bmp=CreateDIBSection(nullptr,&b,DIB_RGB_COLORS,(void**)&mem,nullptr,0);
    if(!out.bmp) return;
    const bool frost=usingFrost();
    const double scale=w/666.,r=radius*.5,hw=w*.5,hh=h*.5;
    // Mirror the GDI window region so the tint is applied exactly once.
    HRGN inner=CreateRoundRectRgn(2,2,w-1,h-1,radius-4,radius-4);
    // The content window ends inside the curve. Only this layer paints
    // the contour, in device pixels, including the fractional edge pixels.
    const double cr=(frost?34.:37.)/255., cg=(frost?36.:39.)/255., cb=(frost?49.:52.)/255.;
    for(int j=0;j<H;j++){
        const double y=j+.5-H*.5;
        const double qy=std::abs(y)-(hh-r);
        for(int i=0;i<W;i++){
            const double x=i+.5-W*.5;
            const double qx=std::abs(x)-(hw-r);
            double dx=std::max(qx,0.),dy=std::max(qy,0.);
            const double d=std::sqrt(dx*dx+dy*dy)+std::min(0.,std::max(qx,qy))-r;
            if(d < (frost?-4.:-52.*scale)){mem[j*W+i]=0;continue;}
            if(d < -4. || (d < -0.5 && PtInRegion(inner,i-pad,j-pad))){
                if(frost){mem[j*W+i]=0;continue;}
                // Opaque backing over the six logical pixels outside the blur.
                // Feather into the native material further inside the panel.
                const double t=sat((d/scale+52.)/44.);
                double a=t*t*(3.-2.*t);
                if(h<104.*scale) {
                    const auto fade=[scale](double distance){
                        const double f=sat((distance/scale-8.)/44.);
                        return f*f*(3.-2.*f);
                    };
                    a=1.-fade(hw-std::abs(x))*fade(hh-y)*fade(hh+y);
                }
                mem[j*W+i]=channel(a)<<24|channel(70*a/255.)<<16|
                            channel(72*a/255.)<<8|channel(85*a/255.);
                continue;
            }
            const double face=sat(.5-d);
            const double rim=face-sat(-.5-d);
            const double base=face*(frost?192./255.:1.);
            const double z=std::max(0.,d/scale-std::clamp(y/hh,-1.,1.)*4.);
            const double shadow=(1.-face)*(.23*std::exp(-.0038*z*z)+.17*std::exp(-.080*z*z))*sat((30.-d/scale)/6.);
            const double line=.155*rim;
            mem[j*W+i]=channel(base+shadow)<<24 | channel(cr*base+line)<<16 |
                         channel(cg*base+line)<<8 | channel(cb*base+line);
        }
    }
    DeleteObject(inner);
}
}
extern "C" __declspec(dllexport) int DrawGlass(HWND hwnd,int w,int h,int pad,int diameter){
    if(w<1||h<1||w>4000||h>3000||pad<1||pad>200)return 0;
    if(frames.size()>18)frames.clear();
    Frame& fr=frames[w*10000+h];
    if(!fr.bmp)render(fr,w,h,pad,diameter);
    if(!fr.bmp)return 0;
    if(!hwnd)return 1;
    HDC dc=CreateCompatibleDC(nullptr);
    HGDIOBJ old=SelectObject(dc,fr.bmp);
    SIZE sz{fr.w,fr.h}; POINT origin{};
    BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
    int ok=UpdateLayeredWindow(hwnd,nullptr,nullptr,&sz,dc,&origin,0,&blend,ULW_ALPHA);
    SelectObject(dc,old); DeleteDC(dc);
    return ok;
}

#include "icons.inc"
