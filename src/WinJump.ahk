#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn All, StdOut
SetWorkingDir(A_ScriptDir)
SetWinDelay(0)
SetTitleMatchMode(3)
CoordMode("Mouse", "Screen")
CoordMode("ToolTip", "Screen")
global testing := A_Args.Length && (A_Args[1] = "--check" || A_Args[1] = "--check-keys")
global zed := EnvGet("LOCALAPPDATA") "\Programs\Zed\bin\Zed.exe"
global prefs := A_ScriptDir "\settings.ini"
global launchKey := IniRead(prefs,"Keyboard","Open","^!Space")
global portsKey := IniRead(prefs,"Keyboard","Ports","^!p")
global projectPath := Trim(IniRead(prefs,"Folders","Projects",""))
global lib := 0
if IniRead(prefs,"Integrations","VirtualDesktops","0")="1" && FileExist(A_ScriptDir "\VirtualDesktopAccessor.dll")
    lib := DllCall("LoadLibraryW","Str",A_ScriptDir "\VirtualDesktopAccessor.dll","Ptr")
global small := true, spotH := 0, heading, hovered := 0, material := false
global frost := false, resizeBackdrop := 0
global drawApp := 0, drawEdge := 0, edge := Gui("-Caption +ToolWindow +E0x08080020","WinJump Shadow")
global toolbar := false, headers := [], scrollMark, rowSizes := [], glass := Gui("-Caption +ToolWindow +E0x08200020","WinJump Material")
global panel := Gui("-Caption +ToolWindow", "WinJump")
global section := 1, entries := [], results := [], cursor := 1, origin := 0
global wheelDelta := 0, wheelQueued := false
global tabs := [], lines := [], first := 1, visibleCount := 7, shown := false
global searchBox, emptyLabel
; Native owner-drawn controls. All dimensions are in logical pixels.
global uiParts := Map(), rowCache := [], ux := {}, fonts := Map(), artwork := Map()
global hintLabel, glyphFont := "Segoe Fluent Icons"
global canvasColor := 0x222431
global core := A_ScriptDir "\JumpCore.dll", packed := "", backState := 0, submenu := false
global coreHandle := DllCall("LoadLibraryW","Str",core,"Ptr")
if !coreHandle
    throw Error("Cannot load JumpCore.dll")
DllCall(core "\Index","Int",0)
global usage,changed
global favFile := EnvGet("LOCALAPPDATA") "\WinJump\usage.tsv"
global sites := Map(), siteGui := 0, siteText := 0, siteStatus := 0
global siteFile := RegExReplace(favFile,"usage\.tsv$","web-aliases.txt")
global siteSettings := Quick("Website aliases","Edit website shortcuts",EditSites,"aliases add alias edit websites shortcuts bookmarks")
LoadSites()
LoadUsage()
OnExit(FlushUsage)
OnError(ReportError)
MakePanel()
if testing && A_Args[1] = "--check" {
    CheckTools()
    ExitApp()
}
A_IconTip := "WinJump"
try TraySetIcon(A_ScriptDir "\..\WinJump.exe")
global startupLink := A_Startup "\WinJump.lnk"
A_TrayMenu.Delete()
A_TrayMenu.Add("Open WinJump", (*) => OpenJump(1))
A_TrayMenu.Add("Local ports", (*) => OpenJump(2))
A_TrayMenu.Add("Quick actions", (*) => OpenJump(3))
A_TrayMenu.Add("Edit website aliases", (*) => EditSites())
A_TrayMenu.Add()
A_TrayMenu.Add("Start with Windows", ToggleStartup)
if FileExist(startupLink)
    A_TrayMenu.Check("Start with Windows")
A_TrayMenu.Add("Edit settings", (*) => Run('"' A_WinDir '\notepad.exe" "' prefs '"'))
A_TrayMenu.Add("Reload settings", (*) => Reload())
A_TrayMenu.Add()
A_TrayMenu.Add("Exit WinJump", (*) => ExitApp())
A_TrayMenu.Default := "Open WinJump"
A_TrayMenu.ClickCount := 1
try {
    Hotkey(launchKey, (*) => OpenJump(1))
    Hotkey(portsKey, (*) => OpenJump(2))
} catch {
    if testing
        throw Error("Invalid keyboard settings")
    MsgBox("Check the Keyboard section of settings.ini, then choose Reload settings in the tray.", "WinJump")
}
if lib {
    Loop 9
        Hotkey("+!" A_Index, Transfer.Bind(A_Index))
}
HotIfWinActive("ahk_class CabinetWClass")
if FileExist(zed)
    Hotkey("^!z", (*) => FolderAction("zed", WinExist("A")))
Hotkey("^!c", (*) => FolderAction("copy", WinExist("A")))
HotIfWinActive()
HotIfWinActive("ahk_id " panel.Hwnd)
Hotkey("Escape", GoBack)
if IniRead(prefs,"Keyboard","CapsNavigation","1")="1" {
    Hotkey("CapsLock & j", (*) => StepBy(1))
    Hotkey("CapsLock & k", (*) => StepBy(-1))
    Hotkey("CapsLock & d", (*) => StepBy(visibleCount))
    Hotkey("CapsLock & u", (*) => StepBy(-visibleCount))
    Hotkey("CapsLock & SC027", (*) => SearchWordBackspace(0x7F,0,0,searchBox.Hwnd))
}
Loop 5
    Hotkey("^" A_Index,ChooseScope.Bind(A_Index))
Hotkey("^j", (*) => StepBy(1))
Hotkey("^k", (*) => StepBy(-1))
Hotkey("Enter", (*) => Activate())
Hotkey("NumpadEnter", (*) => Activate())
Hotkey("Tab", (*) => ChangeTab(Mod(section,5)+1))
Hotkey("+Tab", (*) => ChangeTab(Mod(section+3,5)+1))
Hotkey("F5", (*) => Refresh())
Hotkey("^Enter", (*) => Activate(0,true))
Hotkey("^+c", CopyPortURL)
Hotkey("^p",ToggleFavorite)
HotIfWinActive()
if testing {
    FileAppend("All hotkeys registered.", "*")
    ExitApp()
}
Run('"' A_AhkPath '" "' A_ScriptDir '\WinJumpGuard.ahk" ' ProcessExist() ' ' panel.Hwnd,, "Hide")
if A_Args.Length && A_Args[1] = "--show"
    SetTimer((*) => OpenJump(1), -100)
Persistent()

ToggleStartup(*) {
    global startupLink
    if FileExist(startupLink) {
        FileGetShortcut(startupLink,&target,,&args)
        if target!=A_AhkPath || !InStr(args,A_ScriptFullPath) {
            Notice("Another WinJump shortcut exists. Check shell:startup.")
            return
        }
        FileDelete(startupLink)
        A_TrayMenu.Uncheck("Start with Windows")
        return
    }
    FileCreateShortcut(A_AhkPath,startupLink,A_ScriptDir,'"' A_ScriptFullPath '"',"WinJump",A_ScriptDir "\..\WinJump.exe")
    A_TrayMenu.Check("Start with Windows")
}

ReportError(err, mode) {
    global testing
    if testing {
        FileAppend(err.Message " line " err.Line " " err.What " " err.Extra, "*")
        ExitApp(1)
    }
    try Dismiss()
    Notice("WinJump could not complete this action.  " err.Message)
    return true
}

Notice(msg) {
    ToolTip(msg)
    SetTimer(ClearNotice, -2000)
}
ClearNotice() {
    ToolTip()
}

DesktopCall(name, args*) {
    global lib
    if !lib
        return -1
    addr := DllCall("GetProcAddress", "Ptr", lib, "AStr", name, "Ptr")
    if !addr
        return -1
    args.Push("Int")
    return DllCall(addr, args*)
}

Transfer(num, *) {
    global panel, shown
    if shown
        return
    hwnd := WinExist("A")
    if !StandardWindow(hwnd)
        return
    count := DesktopCall("GetDesktopCount")
    if num > count {
        Notice("Desktop " num " isn't open.")
        return
    }
    if num = DesktopCall("GetCurrentDesktopNumber")+1
        return
    DesktopCall("MoveWindowToDesktopNumber", "Ptr", hwnd, "Int", num-1)
    Sleep(75)
    if DesktopCall("GetWindowDesktopNumber", "Ptr", hwnd) != num-1 {
        Notice("Windows couldn't move this window.")
        return
    }
    BringWindow(hwnd)
}

StandardWindow(id) {
    global panel
    try {
        return id && id != panel.Hwnd && DllCall("IsWindowVisible","Ptr",id) && WinGetTitle(id) != ""
            && !RegExMatch(WinGetClass(id), "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd|Windows.UI.Core.CoreWindow)$")
            && !(WinGetExStyle(id) & 0x80)
    }
    return false
}

BringWindow(id) {
    DetectHiddenWindows(true)
    if !StandardWindow(id) {
        Notice("That window is no longer available.")
        return
    }
    dest := DesktopCall("GetWindowDesktopNumber", "Ptr", id)
    if dest >= 0 && dest != DesktopCall("GetCurrentDesktopNumber") {
        DesktopCall("GoToDesktopNumber", "Int", dest)
        Sleep(120)
    }
    if WinGetMinMax(id) = -1
        WinRestore(id)
    WinActivate(id)
}

WindowEntries() {
    global origin
    previous := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    others := [], here := [], current := DesktopCall("GetCurrentDesktopNumber")
    for id in WinGetList() {
        if !StandardWindow(id)
            continue
        try {
            title := WinGetTitle(id)
            name := RegExReplace(WinGetProcessName(id),"i)\.exe$")
            dn := DesktopCall("GetWindowDesktopNumber", "Ptr", id)
            if dn < 0 && DesktopCall("IsWindowOnCurrentVirtualDesktop", "Ptr", id) = 0
                continue
            label := dn >= 0 ? "D" (dn+1) "   " name : name
            item := {title: title, detail: label, win:id, run: BringWindow.Bind(id)}
            if id = origin || dn != current
                others.Push(item)
            else
                here.Push(item)
        }
    }
    for item in others
        here.Push(item)
    DetectHiddenWindows(previous)
    return here
}

LocalPorts() {
    out := [], seen := Map()
    for family in [2,23] {
        size := 0
        DllCall("iphlpapi\GetExtendedTcpTable","Ptr",0,"UInt*",&size,"Int",1,"UInt",family,"Int",3,"UInt",0)
        if size < 4
            continue
        buf := Buffer(size)
        status := DllCall("iphlpapi\GetExtendedTcpTable","Ptr",buf,"UInt*",&size,"Int",1,"UInt",family,"Int",3,"UInt",0)
        if status
            continue
        stride := (family = 2) ? 24 : 56
        Loop Min(NumGet(buf,0,"UInt"), (buf.Size-4)//stride) {
            off := 4 + (A_Index-1)*stride
            portOff := off + (family = 2 ? 8 : 20)
            port := NumGet(buf,portOff,"UChar") * 256 + NumGet(buf,portOff+1,"UChar")
            pid := NumGet(buf,off+stride-4,"UInt")
            if family = 2 {
                addr := NumGet(buf,off+4,"UInt")
                if addr != 0 && addr != 0x0100007F
                    continue
            } else {
                if NumGet(buf,off,"Int64") || NumGet(buf,off+8,"UInt") || !(NumGet(buf,off+12,"UInt") = 0 || NumGet(buf,off+12,"UInt") = 0x01000000)
                    continue
            }
            key := port "." pid
            if seen.Has(key)
                continue
            seen[key] := 1
            proc := pid = 4 ? "System" : "Windows service"
            try proc := ProcessGetName(pid)
            url := "http://localhost:" port
            out.Push({title: "localhost:" port "     " proc, detail: "PID " pid, run: OpenLocal.Bind(url), url: url, pid:pid, port:port, proc:proc})
        }
    }
    front := [], rest := []
    for it in out {
        if RegExMatch(it.proc,"i)^(node|go|python|java|docker|wsl|nginx|php|postgres|mongo|redis|dotnet|ruby|deno|bun)") || (it.port>=3000 && it.port<10000 && it.pid>4 && it.proc!="Windows service" && it.proc!="svchost.exe")
            front.Push(it)
        else
            rest.Push(it)
    }
    front.Push(rest*)
    return front
}
OpenLocal(url) {
    Run(url)
}
FolderPath(hwnd) {
    folder := ""
    try {
        activeTab := 0
        try activeTab := ControlGetHwnd("ShellTabWindowClass1", hwnd)
        for wnd in ComObject("Shell.Application").Windows {
            try {
                if wnd.HWND != hwnd
                    continue
                if activeTab {
                    browser := ComObjQuery(wnd,"{4C96BE40-915C-11CF-99D3-00AA004AE837}","{000214E2-0000-0000-C000-000000000046}")
                    tabID := 0
                    ComCall(3,browser,"Ptr*",&tabID)
                    if tabID != activeTab
                        continue
                }
                folder := wnd.Document.Folder.Self.Path
                break
            }
        }
    }
    return folder
}
FolderAction(action, hwnd) {
    global zed
    folder := FolderPath(hwnd)
    if !folder || !DirExist(folder) {
        Notice("Open a filesystem folder in Explorer first.")
        return
    }
    if action = "copy" {
        A_Clipboard := folder
        Notice("Copied folder path")
    } else {
        Run('"' zed '" -n "' RTrim(folder,"\") '\."',, "Hide")
    }
}
Pin(id) {
    if !StandardWindow(id) {
        Notice("Select a regular app window first.")
        return
    }
    WinSetAlwaysOnTop(-1,id)
    Notice(WinGetExStyle(id) & 8 ? "Pinned above other windows" : "Unpinned")
}
NewUUID() {
    id := Buffer(16), text := Buffer(78)
    if DllCall("ole32\CoCreateGuid","Ptr",id) != 0
        throw Error("Couldn't generate a UUID.")
    DllCall("ole32\StringFromGUID2","Ptr",id,"Ptr",text,"Int",39)
    return StrLower(Trim(StrGet(text, "UTF-16"),"{}"))
}
CopyValue(kind) {
    A_Clipboard := kind = "UUID" ? NewUUID() : DateDiff(A_NowUTC, "19700101000000", "Seconds")
    Notice("Copied " kind)
}
Launch(path) {
    Run(path)
}
ActionEntries() {
    global sites,siteSettings
    global origin, zed
    list := []
    list.Push(siteSettings)
    for key,site in sites
        list.Push(site)
    if origin && WinExist(origin) && WinGetClass(origin) = "CabinetWClass" {
        if FileExist(zed)
            list.Push({title:"Open this folder in Zed",detail:"Ctrl + Alt + Z",run:FolderAction.Bind("zed",origin)})
        list.Push({title:"Copy folder path",detail:"Ctrl + Alt + C",run:FolderAction.Bind("copy",origin)})
    }
    ; Do not probe a network share or start WSL while building the list.
    if projectPath && !InStr(projectPath,Chr(34)) && RegExMatch(projectPath,"i)^(?:[a-z]:\\|\\\\)")
        list.Push({title:"Projects",detail:"Folder  ·  Explorer",kind:"D",path:projectPath,fid:"action:Projects",alias:"projects wsl linux pj " projectPath,run:OpenProject.Bind(projectPath)})
    list.Push({title:"Toggle always on top",detail:"Current window",run:Pin.Bind(origin)})
    list.Push({title:"Copy a new UUID",detail:"Clipboard",run:CopyValue.Bind("UUID")})
    list.Push({title:"Copy Unix timestamp",detail:"UTC seconds",run:CopyValue.Bind("timestamp")})
    static cache := [], stamp := 0
    if stamp && A_TickCount-stamp<60000 {
        list.Push(cache*)
        return list
    }
    fixedStart := list.Length
    for name,path in Map("Downloads",EnvGet("USERPROFILE") "\Downloads","Documents",A_MyDocuments,"Screenshots",EnvGet("USERPROFILE") "\Pictures\Screenshots","Scripts",EnvGet("USERPROFILE") "\Scripts") {
        if DirExist(path)
            list.Push({title:name,detail:"Explorer",run:Launch.Bind(path)})
    }
    for name,path in Map("Obsidian", A_Programs "\Obsidian.lnk","Zed",A_Programs "\Zed\Zed.lnk","Zen",A_ProgramsCommon "\Zen.lnk","Docker Desktop",EnvGet("LOCALAPPDATA") "\Programs\DockerDesktop\Docker Desktop.exe","Git Bash",A_ProgramsCommon "\Git\Git Bash.lnk") {
        if FileExist(path)
            list.Push({title:name,detail:"Open app",run:Launch.Bind(path)})
    }
    list.Push({title:"Environment variables", detail:"User settings", run:Launch.Bind("rundll32.exe sysdm.cpl,EditEnvironmentVariables")})
    list.Push({title:"Sound mixer",detail:"Windows",run:Launch.Bind("ms-settings:apps-volume")})
    list.Push({title:"Task Manager",detail:"Windows",run:Launch.Bind("taskmgr.exe")})
    list.Push({title:"Startup apps",detail:"Windows",run:Launch.Bind("ms-settings:startupapps")})
    cache := [], stamp := A_TickCount
    Loop list.Length-fixedStart
        cache.Push(list[fixedStart+A_Index])
    return list
}

MakePanel() {
    global panel,tabs,lines,searchBox,emptyLabel,visibleCount,hintLabel,ux,rowCache,glyphFont
    global heading
    global headers,scrollMark
    for fontFile in ["Inter-Regular","Inter-Medium","InterDisplay-Medium"]
        DllCall("gdi32\AddFontResourceExW","Str",A_ScriptDir "\" fontFile ".ttf","UInt",16,"Ptr",0)
    panel.BackColor := "222431"
    InitPaint()
    OnMessage(0x2B,DrawPart)
    OnMessage(0x201,SearchClick)
    OnMessage(0x200,SpotHover)
    OnMessage(0x2A3,ScopeLeave)
    panel.SetFont("s20 w400 q4 cFFFFFF","Inter Display Medium")
    searchBox := panel.AddEdit("x44 y12 w588 h36 -E0x200 -Border -Multi Background222431")
    searchBox.OnEvent("Change",FilterRows)
    hintLabel := panel.AddText("x50 y12 w582 h36 cD6D8DF Background222431 +0x80","")
    hintLabel.OnEvent("Click",ExpandHome)
    for i,label in ["Search","Local ports","Actions","Clipboard","System"] {
        opts := i=1 ? "x7 y4 w38 h50" : "Hidden x" (465+37*(i-2)) " y10 w36 h38"
        tab := Part(opts,"tab",i,label)
        tab.OnEvent("Click",ChooseScope.Bind(i))
        tabs.Push(tab)
    }
    closeButton := Part("Hidden x616 y10 w36 h38","close",0,"Close")
    closeButton.OnEvent("Click",Dismiss)
    tabs.Push(closeButton)
    panel.AddText("x0 y58 w666 h1 Background484854","")
    panel.SetFont("s11 w400 q4 cE2E4ED","Inter Medium")
    Loop 2 {
        title := panel.AddText("Hidden x15 y150 w450 h29 +0x200 Background222431","")
        rule := panel.AddText("Hidden x15 y179 w635 h1 Background494956","")
        more := panel.AddText("Hidden x506 y150 w143 h29 Right +0x200 Background222431","Show More  ↗")
        more.OnEvent("Click",MoreItems)
        headers.Push({title:title,rule:rule,more:more,at:0})
    }
    Loop visibleCount {
        row := Part("Hidden x14 y72 w638 h66","row",A_Index)
        row.OnEvent("Click",PickRow.Bind(A_Index))
        lines.Push(row)
        rowCache.Push("-")
        rowSizes.Push([0,0])
    }
    scrollMark := Part("Hidden x656 y61 w9 h45","scroll")
    panel.SetFont("s11 w400 q4 cD2D4DC","Inter")
    emptyLabel := panel.AddText("x40 y69 w586 h47 Center Hidden +0x200","No matching results")
    panel.OnEvent("Escape",Dismiss)
    panel.OnEvent("Close",Dismiss)
    OnMessage(0x100,NavigateSearch)
    OnMessage(0x020A,PanelWheel)
    OnMessage(0x805A,FlushWheel)
    ; A single-line Win32 edit receives Ctrl+Backspace as WM_CHAR (DEL).
    OnMessage(0x102,SearchWordBackspace)
    InitTypography()
    panel.Show("Hide w666 h58")
    InitMaterial()
    SizeSpot(58,true)
}

SearchWordBackspace(ch, lp, msg, hwnd) {
    global searchBox
    if ch != 0x7F || hwnd != searchBox.Hwnd
        return
    ; Use native selection offsets and an undoable edit. Preserve the suffix.
    offsets := Buffer(8,0)
    SendMessage(0xB0,offsets.Ptr,offsets.Ptr+4,searchBox) ; EM_GETSEL
    start := NumGet(offsets,0,"UInt"), finish := NumGet(offsets,4,"UInt")
    if start = finish {
        if !start
            return 0
        prefix := SubStr(searchBox.Value,1,start)
        ; Skip trailing space, then delete a word or a punctuation run.
        if !RegExMatch(prefix,"(*UCP)(?:\w++|[^\w\s]++)?\s*+\z",&word)
            return 0
        SendMessage(0xB1,word.Pos-1,finish,searchBox) ; EM_SETSEL
    }
    SendMessage(0xC2,1,StrPtr(""),searchBox) ; EM_REPLACESEL
    return 0
}
Part(pos,kind,index:=0,label:="") {
    global panel,uiParts
    ctl := panel.AddText(pos " +0xD",label)
    uiParts[ctl.Hwnd] := {kind:kind, index:index, label:label}
    return ctl
}
DP(n) => Round(n*A_ScreenDPI/96)
Bgr(rgb) => ((rgb & 255)<<16) | (rgb & 0xff00) | (rgb>>16)
InitPaint() {
    global ux, glyphFont
    DllCall("LoadLibrary","Str","gdiplus","Ptr")
    startup := Buffer(24,0), token := 0
    NumPut("UInt",1,startup)
    if DllCall("gdiplus\GdiplusStartup","Ptr*",&token,"Ptr",startup,"Ptr",0)
        throw Error("Windows graphics unavailable")
    ux.token := token
    ref := DllCall("GetDC","Ptr",0,"Ptr")
    ux.dc := DllCall("gdi32\CreateCompatibleDC","Ptr",ref,"Ptr")
    ux.bmp := DllCall("gdi32\CreateCompatibleBitmap","Ptr",ref,"Int",DP(670),"Int",DP(88),"Ptr")
    ux.old := DllCall("gdi32\SelectObject","Ptr",ux.dc,"Ptr",ux.bmp,"Ptr")
    ux.scratch := DllCall("gdi32\CreateCompatibleDC","Ptr",ref,"Ptr")
    DllCall("ReleaseDC","Ptr",0,"Ptr",ref)
    DllCall("gdi32\SetBkMode","Ptr",ux.dc,"Int",1)
    graphics := 0
    DllCall("gdiplus\GdipCreateFromHDC","Ptr",ux.dc,"Ptr*",&graphics)
    ux.g := graphics
    DllCall("gdiplus\GdipSetSmoothingMode","Ptr",ux.g,"Int",4)
    for f in [["scope",17,400,glyphFont],["lens",22,400,glyphFont],["row",15,400,"Inter Medium"],["meta",13.4,400],["text",14.4,400],["icon",17,400,glyphFont],["large",26,400,glyphFont],["mini",13,400,glyphFont],["close",11,400,glyphFont]]
        MakeFont(f*)
    OnExit(EndPaintResources)
}
MakeFont(key,size,weight,face:="Inter") {
    global fonts
    fonts[key] := DllCall("gdi32\CreateFontW","Int",-DP(size),"Int",0,"Int",0,"Int",0,"Int",weight,
        "UInt",0,"UInt",0,"UInt",0,"UInt",1,"UInt",0,"UInt",0,"UInt",4,"UInt",0,"Str",face,"Ptr")
}
EndPaintResources(*) {
    global ux,fonts,artwork
    if ux.HasOwnProp("closeType") && ux.closeType
        DllCall(ux.closeType)
    DllCall("gdi32\DeleteDC","Ptr",ux.scratch)
    for key,h in artwork
        DllCall("gdi32\DeleteObject","Ptr",h)
    DllCall("gdiplus\GdipDeleteGraphics","Ptr",ux.g)
    DllCall("gdi32\SelectObject","Ptr",ux.dc,"Ptr",ux.old)
    DllCall("gdi32\DeleteDC","Ptr",ux.dc)
    DllCall("gdi32\DeleteObject","Ptr",ux.bmp)
    for key,h in fonts
        DllCall("gdi32\DeleteObject","Ptr",h)
    DllCall("gdiplus\GdiplusShutdown","Ptr",ux.token)
}
Box(x,y,w,h,r,rgb,endRGB:=-1) {
    global ux
    x := DP(x), y := DP(y), w := DP(w), h := DP(h), d := 2*DP(r)
    brush := 0, shape := 0
    if endRGB = -1 {
        DllCall("gdiplus\GdipCreateSolidFill","UInt",0xff000000|rgb,"Ptr*",&brush)
    } else {
        rect := Buffer(16)
        NumPut("Int",x,"Int",y-1,"Int",w,"Int",h+2,rect)
        DllCall("gdiplus\GdipCreateLineBrushFromRectI","Ptr",rect,"UInt",0xff000000|rgb,"UInt",0xff000000|endRGB,"Int",1,"Int",0,"Ptr*",&brush)
    }
    if d {
        DllCall("gdiplus\GdipCreatePath","Int",0,"Ptr*",&shape)
        Loop 4 {
            cx := x+((A_Index=2||A_Index=3)?w-d:0)
            cy := y+(A_Index>=3?h-d:0)
            DllCall("gdiplus\GdipAddPathArcI","Ptr",shape,"Int",cx,"Int",cy,"Int",d,"Int",d,"Float",90+A_Index*90,"Float",90)
        }
        DllCall("gdiplus\GdipClosePathFigure","Ptr",shape)
        DllCall("gdiplus\GdipFillPath","Ptr",ux.g,"Ptr",brush,"Ptr",shape)
        DllCall("gdiplus\GdipDeletePath","Ptr",shape)
    } else
        DllCall("gdiplus\GdipFillRectangleI","Ptr",ux.g,"Ptr",brush,"Int",x,"Int",y,"Int",w,"Int",h)
    DllCall("gdiplus\GdipDeleteBrush","Ptr",brush)
}
InitTypography() {
    global ux,headers,hintLabel,emptyLabel,searchBox
    ux.inkType := 0
    libType := DllCall("LoadLibraryW","Str",A_ScriptDir "\JumpType.dll","Ptr")
    if !libType
        return
    init := DllCall("GetProcAddress","Ptr",libType,"AStr","InitType","Ptr")
    if !init
        return
    status := DllCall(init,"Str",A_ScriptDir,"Int",A_ScreenDPI,"Int")
    if status!=1
        return
    ux.inkType := DllCall("GetProcAddress","Ptr",libType,"AStr","InkType","Ptr")
    labelType := DllCall("GetProcAddress","Ptr",libType,"AStr","LabelType","Ptr")
    ux.closeType := DllCall("GetProcAddress","Ptr",libType,"AStr","CloseType","Ptr")
    for hdr in headers {
        DllCall(labelType,"Ptr",hdr.title.Hwnd,"Int",3)
        DllCall(labelType,"Ptr",hdr.more.Hwnd,"Int",4)
    }
    DllCall(labelType,"Ptr",hintLabel.Hwnd,"Int",5)
    DllCall(labelType,"Ptr",emptyLabel.Hwnd,"Int",6)
    DllCall(labelType,"Ptr",searchBox.Hwnd,"Int",7)
}
Ink(txt,face,color,x,y,w,h,align:=0) {
    global ux,fonts
    static rect := Buffer(16)
    NumPut("Int",DP(x),"Int",DP(y),"Int",DP(x+w),"Int",DP(y+h),rect)
    role := face="row"?0:face="meta"?1:face="text"?2:-1
    if role>=0 && ux.inkType && DllCall(ux.inkType,"Ptr",ux.dc,"Str",txt,"Int",role,"Ptr",rect,"Int",align,"UInt",color,"Int")
        return
    DllCall("gdi32\SelectObject","Ptr",ux.dc,"Ptr",fonts[face],"Ptr")
    DllCall("gdi32\SetTextColor","Ptr",ux.dc,"UInt",Bgr(color))
    DllCall("user32\DrawTextW","Ptr",ux.dc,"Str",txt,"Int",-1,"Ptr",rect,"UInt",0x8824|align)
}
Tile(item) {
    global section
    static blue := [0x5CB8FF,0x2270F2], violet := [0xB391FF,0x7049EC], gold := [0xFFBD55,0xE77B16]
    static coral := [0xFF8A95,0xE34561], green := [0x50D7B0,0x0B987D], gray := [0x929BAE,0x555F76]
    global submenu
    if submenu {
        if InStr(item.title,"Copy")
            return [0xE8C8,violet]
        if InStr(item.title,"HTTP")
            return [0xE774,green]
        if item.detail="Tile window"
            return [0xE737,blue]
    }
    if item.HasOwnProp("site") || item.title="Website aliases"
        return [0xE774,blue]
    if item.title="Projects"
        return [0xE8B7,violet]
    if section=4 && !submenu
        return [0xE77F,violet]
    if section=5 && !submenu
        return [0xE9D9,blue]
    if section=2 && !submenu {
        if InStr(item.title,"wsl")
            return [0xE756,green]
        if InStr(item.title,"System") || InStr(item.title,"service")
            return [0xE950,gray]
        return [0xE774,blue]
    }
    if item.HasOwnProp("win") {
        proc := item.detail
        if InStr(proc,"ApplicationFrameHost")
            return [0xE713,gray]
        if RegExMatch(proc,"i)zen|chrome|brave|firefox|edge")
            return [0xE774,gold]
        if RegExMatch(proc,"i)codex|ChatGPT")
            return [0xE8BD,green]
        if InStr(proc,"terminal")
            return [0xE756,violet]
        if InStr(proc,"explorer")
            return [0xE8B7,blue]
        return [0xE737,blue]
    }
    if item.detail="Ctrl + P"
        return [0xE734,gold]
    if item.HasOwnProp("kind") {
        if item.kind="C"
            return [0xE8EF,green]
        if item.kind="F"
            return [0xE8A5,gray]
    }
    switch item.title {
        case "System monitor": return [0xE9D9,blue]
        case "Clipboard history": return [0xE77F,violet]
        case "Tile active window": return [0xE737,gold]
        case "Local ports": return [0xE774,green]
        case "Restart": return [0xE72C,blue]
        case "Shut down","End server process": return [0xE7E8,coral]
        case "Toggle always on top": return [0xE718,coral]
        case "Copy a new UUID": return [0xE8C8,violet]
        case "Copy Unix timestamp": return [0xE823,gold]
        case "Downloads": return [0xE896,green]
        case "Documents": return [0xE8A5,blue]
        case "Scripts","Git Bash": return [0xE756,gray]
        case "Screenshots": return [0xEB9F,violet]
        case "Zen": return [0xE774,gold]
        case "Obsidian": return [0xE70F,violet]
        case "Sound mixer": return [0xE767,coral]
        case "Task Manager": return [0xE9D9,green]
    }
    if item.detail="Open app"
        return [0xE74C,blue]
    return item.detail="User settings" ? [0xE713,gray] : [0xE8B7,blue]
}
; Cache only reusable artwork, never window titles or other user text.
ReuseArt(key,target,w,h) {
    global ux,artwork
    if !artwork.Has(key)
        return false
    DllCall("gdi32\SelectObject","Ptr",ux.scratch,"Ptr",artwork[key],"Ptr")
    DllCall("gdi32\BitBlt","Ptr",target,"Int",0,"Int",0,"Int",w,"Int",h,"Ptr",ux.scratch,"Int",0,"Int",0,"UInt",0xCC0020)
    return true
}
StoreArt(key,w,h) {
    global ux,artwork
    if artwork.Count>=86
        return
    bmp := DllCall("gdi32\CreateCompatibleBitmap","Ptr",ux.dc,"Int",w,"Int",h,"Ptr")
    if !bmp
        return
    artwork[key] := bmp
    DllCall("gdi32\SelectObject","Ptr",ux.scratch,"Ptr",bmp,"Ptr")
    DllCall("gdi32\BitBlt","Ptr",ux.scratch,"Int",0,"Int",0,"Int",w,"Int",h,"Ptr",ux.dc,"Int",0,"Int",0,"UInt",0xCC0020)
}
FolderArt(x,y,size) {
    u := size/32
    Box(x,y+4*u,15*u,12*u,3*u,0xA5E1FF,0x54B7F4)
    Box(x,y+7*u,32*u,22*u,3*u,0x5BBFF9,0x2196DE)
    Box(x+1*u,y+9*u,30*u,8*u,2*u,0xEBF8FF,0x93D7FF)
    Box(x,y+10*u,32*u,19*u,3*u,0xA4E4FF,0x239EEB)
}
IconsReady(*) {
    if shown
        SetTimer(RefreshIcons,-16)
}
RefreshIcons() {
    if !shown || small
        return
    for n,line in lines {
        idx := first+n-1
        if idx<=results.Length && results[idx].HasOwnProp("kind") && results[idx].kind="A"
            line.Redraw()
    }
}
DrawRow(idx,width,height) {
    global results,cursor,section,ux,canvasColor
    if idx>results.Length
        return
    it := results[idx], active := idx=cursor, tall := height>DP(48)
    h := Round(height*96/A_ScreenDPI)
    tileInfo := Tile(it), glyph := tileInfo[1], hues := tileInfo[2]
    folder := (it.HasOwnProp("kind") && it.kind="D") || RegExMatch(it.title,"^(Documents|Downloads|Scripts|Screenshots|Projects)$")
    native := drawApp && it.HasOwnProp("kind") && it.kind="A" && it.HasOwnProp("path")
    key := "r" native ":" glyph ":" hues[1] ":" active ":" width ":" height ":" (!!folder)
    if !ReuseArt(key,ux.dc,width,height) {
        DllCall("gdiplus\GdipGraphicsClear","Ptr",ux.g,"UInt",0xff000000|canvasColor)
        if active {
            r := tall?14:8
            Box(0,0,637,h-1,r,0x787D8E,0x525969)
            Box(1,1,635,h-3,r-1,0x474E61,0x40485B)
        } else if tall
            Box(2,h-1,632,0.8,0,0x454652)
        if native {
            ; Paint the icon after the shared background is cached.
        } else if folder
            FolderArt(tall?16:5,tall?(h-32)/2:(h-19)/2,tall?32:19)
        else if tall || it.detail="Open app" || it.HasOwnProp("win") {
            z := tall?32:19, x := tall?16:5, y := (h-z)/2
            Box(x,y,z,z,tall?7:5,hues[1],hues[2])
            Ink(Chr(glyph),tall?"icon":"mini",0xFFFFFF,x,y,z,z,1)
        } else
            Ink(Chr(glyph),"mini",0xDFE1EE,3,0,23,h,1)
        StoreArt(key,width,height)
    }
    if native {
        sz := tall?32:19, ix := tall?16:5, iy := (h-sz)/2
        if !DllCall(drawApp,"Ptr",panel.Hwnd,"Ptr",ux.dc,"Str",it.path,"Int",DP(ix),"Int",DP(iy),"Int",DP(sz),"Int") {
            Box(ix,iy,sz,sz,tall?7:5,hues[1],hues[2])
            Ink(Chr(glyph),tall?"icon":"mini",0xFFFFFF,ix,iy,sz,sz,1)
        }
    }
    fg := 0xFFFFFF, muted := active ? 0xF6F7FF : 0xDADEE9
    starred := it.HasOwnProp("star") && it.star
    title := it.title, detail := it.detail
    if it.HasOwnProp("url") {
        bits := StrSplit(title,"     ",,2)
        title := bits[1], detail := bits[2] "   ·   " detail
    }
    if tall {
        Ink(title,"row",fg,62,(h-38)/2,543,20)
        Ink(detail,"meta",muted,62,h/2,551,19)
    } else if it.HasOwnProp("url") {
        Ink(title,"text",fg,33,0,177,h)
        Ink(bits[2],"text",fg,220,0,272,h)
        Ink(it.detail,"meta",muted,500,0,118,h,2)
    } else {
        showDetail := (section!=1 || it.HasOwnProp("site") || it.HasOwnProp("path") || it.HasOwnProp("win")) && detail!="Open app" && detail!="Copy text"
        Ink(title,"text",fg,33,0,showDetail?380:565,h)
        if showDetail
            Ink(detail,"meta",muted,420,0,182,h,2)
    }
    if starred
        Ink(Chr(0xE735),"mini",0xFFE3A8,605,0,24,h,1)
    else if !tall && it.HasOwnProp("view")
        Ink(Chr(0xE8A7),"mini",muted,608,0,22,h,1)
}

DrawPart(wp,lp,msg,hwnd) {
    global panel,uiParts,ux,first,section,canvasColor
    if hwnd!=panel.Hwnd || NumGet(lp,0,"UInt")!=5
        return
    h := NumGet(lp,24,"Ptr")
    if !uiParts.Has(h)
        return
    Critical()
    piece := uiParts[h], idx := piece.index
    dc := NumGet(lp,32,"Ptr"), width := NumGet(lp,48,"Int"), height := NumGet(lp,52,"Int")
    if piece.kind!="row" && piece.kind!="scroll" {
        key := piece.kind idx ":" (section=idx) "/" (hovered=h) ":" width ":" height
        if ReuseArt(key,dc,width,height)
            return 1
        DllCall("gdiplus\GdipGraphicsClear","Ptr",ux.g,"UInt",0xff000000|canvasColor)
    }
    switch piece.kind {
        case "row": DrawRow(first+idx-1,width,height)
        case "tab","close": DrawScope(piece,h)
        case "scroll":
            DllCall("gdiplus\GdipGraphicsClear","Ptr",ux.g,"UInt",0xff000000|canvasColor)
            Box(0,1,8,Max(8,Round(height*96/A_ScreenDPI)-2),4,0x8B8B95)
    }
    if piece.kind!="row" && piece.kind!="scroll"
        StoreArt(key,width,height)
    DllCall("gdi32\BitBlt","Ptr",dc,"Int",0,"Int",0,"Int",width,"Int",height,"Ptr",ux.dc,"Int",0,"Int",0,"UInt",0xCC0020)
    return 1
}

NavigateSearch(vk, lp, msg, hwnd) {
    global shown, searchBox, visibleCount, siteText
    if siteText && hwnd=siteText.Hwnd && vk=0x53 && GetKeyState("Control") {
        SaveSites()
        return 0
    }
    if !shown || hwnd != searchBox.Hwnd
        return
    switch vk {
        case 0x28: StepBy(1)
        case 0x26: StepBy(-1)
        case 0x22: StepBy(visibleCount)
        case 0x21: StepBy(-visibleCount)
        default: return
    }
    return 0
}
HideIfBlurred() {
    global panel,shown
    if shown && !WinActive("ahk_id " panel.Hwnd)
        Dismiss()
}
Dismiss(*) {
    ResetWheel()
    global shown, panel, entries, results, packed, backState, submenu, searchBox,section
    CancelWork()
    if section=4
        searchBox.Value := ""
    packed := "",backState := 0,submenu := false
    SetTimer(HideIfBlurred,0)
    shown := false
    ResetHover()
    panel.Hide()
    ToolbarShow(false)
    if material
        glass.Hide()
    if drawEdge
        edge.Hide()
    entries := [], results := []
    SetTimer(PrepareBar,-75)
}
PrepareBar() {
    global shown
    if !shown
        SizeSpot(58,true)
}
OpenJump(n) {
    global panel, origin, shown, section, searchBox
    if shown && section = n {
        Dismiss()
        return
    }
    SetTimer(PrepareBar,0)
    if !shown
        origin := WinExist("A")
    ChangeTab(n,!shown && n=1)
    MouseGetPos(&px,&py)
    area := MonitorGetPrimary()
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index,&x1,&y1,&x2,&y2)
        if px >= x1 && px < x2 && py >= y1 && py < y2
            area := A_Index
    }
    MonitorGetWorkArea(area,&x1,&y1,&x2,&y2)
    scale := A_ScreenDPI/96
    x := Max(x1, Round((x1+x2-666*scale)/2))
    y := Max(y1, Round(y1+(y2-y1-482*scale)*0.34))
    pos := "x" x " y" y " w666 h" spotH
    PlaceGlass(x,y)
    panel.Show(pos)
    DllCall("RedrawWindow","Ptr",panel.Hwnd,"Ptr",0,"Ptr",0,"UInt",0x185)
    shown := true
    SetTimer(HideIfBlurred,200)
    searchBox.Focus()
}

ChangeTab(n,compact:=false,*) {
    global small
    small := compact && n=1
    ResetHover()
    global section,tabs,searchBox,shown,hintLabel,rowCache,backState,submenu,emptyLabel
    CancelWork()
    section := n,backState := 0,submenu := false
    if shown
        for i,tab in tabs
            tab.Redraw()
    hintLabel.Text := ["Spotlight Search","Search Local Ports","Search Actions","Search Clipboard","System Monitor"][n]
    if searchBox.Value!=""
        searchBox.Value := ""
    hintLabel.Redraw()
    Refresh(false)
    if shown
        searchBox.Focus()
}
Refresh(force:=true,*) {
    global section,entries,core,packed,origin,emptyLabel,submenu,testing,windowSearch,homeOnly
    if submenu
        return
    CancelWork()
    emptyLabel.Text := section=4 ? "Reading Windows clipboard history…" : section=5 ? "Reading system usage…" : "No matches. Try a shorter search."
    if section=1 {
        DllCall(core "\Index","Int",!!force)
        entries := HomeItems()
        entries.Push(ActionEntries()*)
        entries.Push(TileOptions(origin)*)
        entries := HomeRank(entries,true)
        windowSearch := false, homeOnly := entries.Clone()
        SetTimer(PrepareWindows,-60)
    } else if section=2
        entries := LocalPorts()
    else if section=3 {
        entries := ActionEntries()
        entries.Push(HomeItems()*)
        entries.Push(TileOptions(origin)*)
        entries := HomeRank(entries,false)
    } else {
        entries := []
        if section=4 && !testing {
            DllCall(core "\History")
            SetTimer(PollData,-55)
        }
        if section=5
            StartMetrics()
    }
    packed := Pack(entries)
    FilterRows()
}
PrepareWindows(*) {
    global section,shown,submenu,entries,packed,windowSearch
    if !shown || section!=1 || submenu || windowSearch
        return
    Critical()
    wins := WindowEntries()
    entries.Push(wins*)
    packed .= Pack(wins)
    windowSearch := true
}
FilterRows(draw:=true,*) {
    ResetWheel()
    global entries,results,cursor,first,searchBox,packed,section,submenu,emptyLabel,homeOnly
    cursor := 1, first := 1
    global small
    q := Trim(searchBox.Value)
    if searchBox.Value!="" || submenu || section!=1
        small := false
    if entries.Length && (section=4 || section=5)
        emptyLabel.Text := "No matches. Try a shorter search."
    if section=1 && !submenu && q!=""
        PrepareWindows()
    results := q="" ? (section=1 && !submenu ? homeOnly : entries) : FindMatches(q,entries,packed,section=1&&!submenu)
    if q!="" && (section=1 || section=3) && !submenu
        results := PrioritizeSite(Rank(results,q),q)
    if draw
        Paint()
}

; WM_MOUSEWHEEL is scoped to this window. Keep fractional touchpad deltas
; and combine bursts into one redraw without registering wheel hotkeys.
PanelWheel(wp,lp,msg,hwnd) {
    global panel,shown,wheelDelta,wheelQueued
    if !shown || (hwnd!=panel.Hwnd && !DllCall("IsChild","Ptr",panel.Hwnd,"Ptr",hwnd))
        return
    delta := (wp>>16) & 0xFFFF
    wheelDelta -= delta>=0x8000 ? delta-0x10000 : delta
    if !wheelQueued && Abs(wheelDelta)>=120 {
        wheelQueued := true
        PostMessage(0x805A,0,0,,panel.Hwnd)
    }
    return 0
}
ResetWheel() {
    global wheelDelta,wheelQueued
    wheelDelta := 0,wheelQueued := false
}
FlushWheel(wp,lp,msg,hwnd) {
    global panel,shown,wheelDelta,wheelQueued,results,cursor,first,visibleCount
    if hwnd!=panel.Hwnd || !wheelQueued
        return
    Critical()
    wheelQueued := false
    steps := (wheelDelta<0 ? -1 : 1)*(Abs(wheelDelta)//120)
    wheelDelta -= steps*120
    if !shown || !steps || !results.Length || !WinActive(panel.Hwnd)
        return 0
    global small
    small := false
    cursor := Mod(Mod(cursor-1+steps,results.Length)+results.Length,results.Length)+1
    first := Min(cursor,Max(first,cursor-visibleCount+1))
    Paint()
    return 0
}
StepBy(amount) {
    global cursor,results,visibleCount,first
    if !results.Length
        return
    if small {
        ExpandHome()
        if amount>0
            return
    }
    cursor += amount
    if cursor > results.Length
        cursor := amount=1 ? 1 : results.Length
    if cursor < 1
        cursor := amount=-1 ? results.Length : 1
    first := Min(cursor,Max(first,cursor-visibleCount+1))
    Paint()
}
Paint() {
    global lines,cursor,results,first,emptyLabel,hintLabel,searchBox,rowCache,section
    global submenu
    static hadQuery := false
    hasQuery := searchBox.Value!=""
    if hasQuery!=hadQuery {
        hintLabel.Visible := !hasQuery
        hadQuery := hasQuery
    }
    LayoutSpot()
    if small
        return
    static hadRows := true
    hasRows := !!results.Length
    if hasRows!=hadRows {
        emptyLabel.Visible := !hasRows
        hadRows := hasRows
    }
    for i,row in lines {
        idx := first+i-1
        if idx > results.Length {
            if rowCache[i]!="-"
                row.Visible := false
            rowCache[i] := "-"
            continue
        }
        item := results[idx]
        key := section "|" rowSizes[i][2] "|" (idx=cursor) "|" (item.HasOwnProp("star") && item.star) "|" item.title "|" item.detail
        if rowCache[i] == key
            continue
        if rowCache[i] = "-"
            row.Visible := true
        rowCache[i] := key
        row.Text := item.title "   " item.detail

    }
}
PickRow(i,*) {
    global first
    Activate(first+i-1)
}
Activate(idx:=0,options:=false) {
    global cursor,results,section,submenu,origin
    if small {
        ExpandHome()
        return
    }
    idx := idx ? idx : cursor
    if idx<1 || idx>results.Length
        return
    it := results[idx]
    if options && !submenu {
        ShowOptions(ExtraActions(it),"Options")
        return
    }
    if it.HasOwnProp("toggle") {
        MarkFavorite(it.toggle)
        return
    }
    if it.HasOwnProp("view") {
        Learn(it)
        ChangeTab(it.view)
        return
    }
    if it.HasOwnProp("layouts") {
        Learn(it)
        layouts := TileOptions(it.layouts)
        SetKeys(layouts)
        ShowOptions(layouts,"Choose a layout")
        return
    }
    if it.HasOwnProp("clip") {
        CopyClip(it.clip)
        return
    }
    task := it.run
    Dismiss()
    task.Call()
    Learn(it)
}
CopyPortURL(*) {
    global cursor,results
    if results.Length && results[cursor].HasOwnProp("url") {
        url := results[cursor].url
        Dismiss()
        CopyText(url)
    }
}
ShowOptions(items,label) {
    global section,entries,packed,searchBox,hintLabel,submenu,backState,first,cursor,emptyLabel
    SetTimer(StartMetrics,0)
    SetTimer(PollData,0)
    if !submenu
        backState := {q:searchBox.Value,items:entries,pos:cursor,start:first,hint:hintLabel.Text}
    submenu := true,entries := items,packed := Pack(items)
    if searchBox.Value!=""
        searchBox.Value := ""
    hintLabel.Text := label "…"
    hintLabel.Redraw()
    emptyLabel.Text := "No matching actions."
    FilterRows()
    searchBox.Focus()
}
GoBack(*) {
    global section,entries,packed,searchBox,hintLabel,submenu,backState,first,cursor,results
    if !submenu {
        Dismiss()
        return
    }
    submenu := false
    state := backState, backState := 0
    entries := state.items, packed := Pack(entries)
    if searchBox.Value!=state.q
        searchBox.Value := state.q
    hintLabel.Text := state.hint
    hintLabel.Redraw()
    SendMessage(0xB1,-1,-1,searchBox)
    FilterRows(false)
    cursor := Max(1,Min(state.pos,results.Length)),first := Min(cursor,state.start)
    Paint()
    searchBox.Focus()
    if section=5
        SetTimer(StartMetrics,-1000)
}

CheckTools() {
    global entries, results, cursor, searchBox, first, panel, lib
    if !ux.inkType
        throw Error("DirectWrite initialization failed")
    ChangeTab(1,true)
    searchBox.Value := "hello world"
    SendMessage(0xB1,11,11,searchBox)
    SearchWordBackspace(0x7F,0,0,searchBox.Hwnd)
    if searchBox.Value!="hello "
        throw Error("Word deletion failed")
    SendMessage(0xB1,1,4,searchBox)
    SearchWordBackspace(0x7F,0,0,searchBox.Hwnd)
    if searchBox.Value!="ho "
        throw Error("Selection deletion failed")
    searchBox.Value := ""
    n := DesktopCall("GetDesktopCount")
    if lib && n < 1
        throw Error("Virtual desktop check failed")
    FileAppend("WinJump self-test | ", "*")
    for i in [1,2,3] {
        ChangeTab(i)
        FileAppend("section " i " has " results.Length " | ", "*")
        if i!=2 && !results.Length
            throw Error("Empty section " i)
        if i=2 && A_Args.Length>1 {
            searchBox.Value := "localhost:" A_Args[2]
            FilterRows()
            if !results.Length || results[1].url != "http://localhost:" A_Args[2]
                throw Error("Listener not found")
        }
    }
    StepBy(-1)
    if cursor != results.Length
        throw Error("Wrap failed")
    StepBy(1)
    if cursor != 1 || first != 1
        throw Error("Scroll failed")
    for scope in [1,3] {
        ChangeTab(scope)
        searchBox.Value := "GH   pr"
        FilterRows()
        if !results.Length || results[1].site!="https://github.com/pulls/inbox"
            throw Error("Alias ranking failed")
        searchBox.Value := "aliases"
        FilterRows()
        if results[1]!=siteSettings
            throw Error("Alias editor missing")
    }
    for invalid in ["bad = file:///a","aliases = https://example.org","foo = https://a" Chr(10) "FOO = https://b"] {
        try ParseSites(invalid)
        catch Error
            continue
        throw Error("Invalid alias accepted")
    }
    searchBox.Value := "copy uuid"
    FilterRows()
    if results.Length != 1 || StrLen(NewUUID()) != 36
        throw Error("Search or UUID check failed")
    searchBox.Value := "missing.zzzzzzz"
    FilterRows()
    if results.Length
        throw Error("Empty result test failed")
    ChangeTab(1,true)
    if !small
        throw Error("Expected compact mode")
    searchBox.Value := "2450 * 1.18"
    FilterRows()
    if results.Length!=1 || results[1].title!="=  2891"
        throw Error("Calculator test failed")
    ChangeTab(1)
    searchBox.Value := "system monitor"
    FilterRows()
    ToggleFavorite()
    if !results[1].star
        throw Error("Pin test failed")
    ToggleFavorite()
    ChangeTab(1)
    firstItem := results[1]
    Learn(firstItem)
    if !usage.Has(firstItem.fid)
        throw Error("Ranking test failed")
    Dismiss()
    FileAppend("PASS", "*")
}

Quick(title,detail,task,alias:="") {
    return {title:title,detail:detail,run:task,alias:alias}
}
GoView(title,n,alias:="") {
    return {title:title,detail:"Open view",view:n,alias:alias}
}
TileOptions(target) {
    list := []
    for i,layout in ["Left half","Right half","Left third","Middle third","Right third","Left two thirds","Right two thirds","Top left","Top right","Bottom left","Bottom right","Maximize","Center"] {
        list.Push(Quick(layout,"Tile window",SnapWindow.Bind(target,i),"snap layout " layout))
    }
    return list
}
SnapWindow(target,i) {
    if !StandardWindow(target) {
        Notice("Select an app window before opening WinJump.")
        return
    }
    mon := DllCall("MonitorFromWindow","Ptr",target,"UInt",2,"Ptr")
    info := Buffer(40,0)
    NumPut("UInt",40,info)
    if !DllCall("GetMonitorInfoW","Ptr",mon,"Ptr",info)
        return
    x := NumGet(info,20,"Int"), y := NumGet(info,24,"Int")
    w := NumGet(info,28,"Int")-x, h := NumGet(info,32,"Int")-y
    if WinGetMinMax(target)
        WinRestore(target)
    if i=12
        WinMaximize(target)
    else {
        sizes := [[0,0,1/2,1],[1/2,0,1,1],[0,0,1/3,1],[1/3,0,2/3,1],[2/3,0,1,1],[0,0,2/3,1],[1/3,0,1,1],[0,0,1/2,1/2],[1/2,0,1,1/2],[0,1/2,1/2,1],[1/2,1/2,1,1],[0,0,1,1],[0.15,0.1,0.85,0.9]]
        rect := sizes[i]
        WinGetPos(&ox,&oy,&ow,&oh,target)
        frame := Buffer(16,0)
        if !DllCall("dwmapi\DwmGetWindowAttribute","Ptr",target,"UInt",9,"Ptr",frame,"UInt",16) {
            left := NumGet(frame,0,"Int")-ox, top := NumGet(frame,4,"Int")-oy
            right := ox+ow-NumGet(frame,8,"Int"), bottom := oy+oh-NumGet(frame,12,"Int")
        } else
            left := top := right := bottom := 0
        l := Round(w*rect[1]), t := Round(h*rect[2])
        WinMove(x+l-left,y+t-top,Round(w*rect[3])-l+left+right,Round(h*rect[4])-t+top+bottom,target)
    }
    WinActivate(target)
}
PowerAction(reboot) {
    global testing
    label := reboot ? "Restart" : "Shut down"
    if testing
        return false
    if MsgBox(label " this PC now? Save your work first. Windows will ask apps to close.", "WinJump  ·  " label, "YesNo Icon! Default2")="Yes"
        Shutdown(reboot ? 2 : 1)
}
CopyText(value) {
    A_Clipboard := value
    Notice("Copied")
}
Reveal(path) {
    Run('explorer.exe /select,"' path '"')
}
OpenProject(path) {
    Run('"' A_WinDir '\explorer.exe" "' path '"')
}
OpenItem(path,kind) {
    if kind="F" && !RegExMatch(path,"i)\.(pdf|txt|md|png|jpe?g|gif|webp|docx|xlsx|pptx|csv|mp[34]|wav|mov|mkv|webm)$")
        Reveal(path)
    else if InStr(path,"shell:AppsFolder\")=1
        Run('explorer.exe "' path '"')
    else
        Run('"' path '"')
}
StopListener(it) {
    global testing
    if testing || it.pid<=4 || it.pid=ProcessExist()
        return
    handle := DllCall("OpenProcess","UInt",0x101001,"Int",0,"UInt",it.pid,"Ptr")
    if !handle {
        Notice("Windows denied access or the process exited.")
        return
    }
    try {
        if ProcessGetName(it.pid)!=it.proc
            return
        if MsgBox("End " it.proc " (PID " it.pid ") listening on port " it.port "? This stops the whole process, including its other ports. Unsaved work may be lost.","WinJump  ·  End server","YesNo Icon! Default2")!="Yes"
            return
        for current in LocalPorts() {
            if current.port=it.port && current.pid=it.pid && current.proc=it.proc {
                if !DllCall("TerminateProcess","Ptr",handle,"UInt",1)
                    Notice("Windows could not stop that process.")
                return
            }
        }
        Notice("The listener changed. No process was stopped.")
    } finally {
        DllCall("CloseHandle","Ptr",handle)
    }
}
CanStop(it) {
    if it.pid<=4 || it.pid=ProcessExist() || RegExMatch(it.proc,"i)^(System|Windows service|wsl.*|svchost.exe|lsass.exe|services.exe|wininit.exe|winlogon.exe|csrss.exe|smss.exe|explorer.exe|AutoHotkey.*)$")
        return false
    try {
        exe := ProcessGetPath(it.pid)
        return exe && !InStr(exe,A_WinDir "\")
    }
    return false
}
ExtraActions(it) {
    global origin
    if it.HasOwnProp("url") {
        list := [Quick("Copy URL",it.url,CopyText.Bind(it.url)),Quick("Open HTTP","Browser",it.run),Quick("Copy port",it.port,CopyText.Bind(it.port)),Quick("Copy PID",it.pid,CopyText.Bind(it.pid)),Quick("Task Manager","Inspect",Launch.Bind("taskmgr.exe"))]
        if CanStop(it)
            list.Push(Quick("End server process","Confirm first",StopListener.Bind(it)))
        return list
    }
    if it.HasOwnProp("clip")
        return [Quick("Copy full text","Clipboard",it.run),Quick("Copy as a single line","Clipboard",CopyText.Bind(Trim(it.title))),Quick("Open Windows history","Win + V",(*) => Send("#v"))]
    if it.HasOwnProp("view") || it.HasOwnProp("layouts")
        list := [it]
    else
        list := [Quick(it.title,it.detail,it.run)]
    if it.HasOwnProp("fid") {
        list[1] := it
        list.InsertAt(2,{title:(it.HasOwnProp("star") && it.star) ? "Unpin from Search" : "Pin to Search",detail:"Ctrl + P",toggle:it})
    }
    if it.HasOwnProp("site") {
        list.Push(Quick("Copy URL",it.site,CopyText.Bind(it.site)))
        list.Push(Quick("Edit website aliases","Shortcuts",EditSites.Bind(it.title)))
        return list
    }
    if it.HasOwnProp("path") && !InStr(it.path,"shell:AppsFolder\") {
        list.Push(Quick("Show in Explorer","Location",Reveal.Bind(it.path)))
        list.Push(Quick("Copy full path","Clipboard",CopyText.Bind(it.path)))
        if (it.kind="F" || it.kind="D") && FileExist(zed)
            list.Push(Quick("Open in Zed","Editor",EditPath.Bind(it.path)))
    }
    if it.HasOwnProp("win") {
        list.Push(Quick("Toggle always on top","Window",Pin.Bind(it.win)))
        if !lib || DesktopCall("IsWindowOnCurrentVirtualDesktop","Ptr",it.win)=1
            list.Push({title:"Tile this window",detail:"Layouts",layouts:it.win})
    } else if !it.HasOwnProp("layouts") && origin
        list.Push({title:"Tile active window",detail:"Layouts",layouts:origin})
    list.Push(Quick("Copy result title","Clipboard",CopyText.Bind(it.title)))
    return list
}
EditPath(path) {
    global zed
    Run('"' zed '" -n "' path '"',, "Hide")
}
HomeItems() {
    global origin
    return [GoView("Local ports",2,"ports localhost server pid"),GoView("System monitor",5,"cpu ram memory disk usage performance processes"),GoView("Clipboard history",4,"clipboard copy paste"),{title:"Tile active window",detail:"Layouts",layouts:origin,alias:"snap window tiling resize"},Quick("Shut down","Confirm first",PowerAction.Bind(false),"shutdown power off"),Quick("Restart","Confirm first",PowerAction.Bind(true),"reboot restart pc")]
}
Pack(items) {
    text := ""
    for it in items {
        tags := it.HasOwnProp("alias") ? it.alias : it.detail
        text .= RegExReplace(it.title,"[\r\n\t]"," ") Chr(9) RegExReplace(tags,"[\r\n\t]"," ") Chr(10)
    }
    return text
}
FindMatches(q,items,packed,universal) {
    global core
    found := []
    ptr := DllCall(core "\FindItems","Str",SubStr(q,1,256),"Str",packed,"Int",universal,"Ptr")
    for lineText in StrSplit(StrGet(ptr),Chr(10)) {
        if lineText=""
            continue
        fields := StrSplit(lineText,Chr(9)), kind := fields[1], name := fields[2], dest := fields[3]
        if kind="I" {
            found.Push(items[Integer(name)])
            continue
        }
        if kind="C" {
            found.Push({title:"=  " name, detail:"Copy result",run:CopyText.Bind(name),kind:"C"})
            continue
        }
        found.Push(CatalogRow(kind,name,dest))
    }
    return found
}
CancelWork() {
    global core,section,lines,rowCache
    SetTimer(PollData,0)
    SetTimer(StartMetrics,0)
    if section=4 {
        DllCall(core "\ClearHistoryView")
        for i,row in lines {
            rowCache[i] := "-"
            row.Visible := false
            row.Text := ""
        }
    }
}
StartMetrics() {
    global section,core,shown
    if section!=5
        return
    DllCall(core "\MonitorNow")
    SetTimer(PollData,-45)
}
PollData() {
    global section,core,entries,packed,shown,testing,emptyLabel,results,first,cursor
    if !shown || submenu || (section!=4 && section!=5)
        return
    Critical()
    raw := StrGet(DllCall(core "\Data","Int",section=4 ? 0 : -1,"Ptr"))
    if raw="" {
        SetTimer(PollData,-70)
        return
    }
    if section=4 && SubStr(raw,1,1)="!" && !InStr(raw,Chr(10)) {
        emptyLabel.Text := SubStr(raw,2)
        return
    }
    data := []
    for lineText in StrSplit(raw,Chr(10)) {
        if lineText=""
            continue
        if section=4
            data.Push({title:lineText,detail:"Copy text",clip:A_Index,run:CopyClip.Bind(A_Index)})
        else {
            bits := StrSplit(lineText,Chr(9))
            data.Push(Quick(bits[1],bits[2],Launch.Bind("taskmgr.exe")))
        }
    }
    entries := data,packed := Pack(entries)
    oldPos := cursor, oldFirst := first
    FilterRows(false)
    cursor := Min(oldPos,Max(1,results.Length)), first := Min(cursor,oldFirst)
    Paint()
    if section=5
        SetTimer(StartMetrics,-1450)
}
CopyClip(idx) {
    global core
    value := StrGet(DllCall(core "\Data","Int",idx,"Ptr"))
    Dismiss()
    if value!=""
        CopyText(value)
}

; Keep the hot path in memory. Record launches, never the text of searches.
LoadUsage() {
    global favFile, usage, changed
    usage := Map(), usage.CaseSense := "Off", changed := false
    if testing || !FileExist(favFile) {
        if projectPath
            usage["action:Projects"] := {hits:0,when:"20000101000000",pin:1,saved:0}
        return
    }
    loop parse FileRead(favFile,"UTF-8"), "`n", "`r" {
        fields := StrSplit(A_LoopField,Chr(9))
        if fields.Length!=6 || !RegExMatch(fields[1],"^(?:action|A|F|D):") || !RegExMatch(fields[2],"^\d{1,8}$") || !RegExMatch(fields[3],"^\d{14}$") || !RegExMatch(fields[4],"^\d{1,9}$")
            continue
        try {
            DateDiff(A_NowUTC,fields[3],"Days")
            key := fields[1], title := fields[5], path := fields[6]
            saved := 0
            if SubStr(key,1,7)!="action:" {
                kind := SubStr(key,1,1)
                if key!=kind ":" path || !title || InStr(path,Chr(34)) || !RegExMatch(path,"i)^(?:[A-Z]:\\|shell:AppsFolder\\)")
                    continue
                if kind="A" && !RegExMatch(path,"i)(\.lnk$|^shell:AppsFolder\\)")
                    continue
                saved := CatalogRow(kind,title,path)
            }
            usage[key] := {hits:Integer(fields[2]),when:fields[3],pin:Integer(fields[4]),saved:saved}
        }
    }
}
FlushUsage(*) {
    global favFile,usage,changed
    if testing || !changed
        return
    text := "", sep := Chr(9)
    for key,stat in usage {
        title := stat.saved ? stat.saved.title : ""
        path := stat.saved ? stat.saved.path : ""
        text .= key sep stat.hits sep stat.when sep stat.pin sep title sep path Chr(10)
    }
    SplitPath(favFile,,&parentDir)
    DirCreate(parentDir)
    tmp := favFile "." ProcessExist() ".tmp"
    fh := FileOpen(tmp,"w","UTF-8-RAW")
    fh.Write(text)
    fh.Close()
    FileMove(tmp,favFile,1)
    changed := false
}
CatalogRow(kind,name,dest) {
    SplitPath(dest,,&parentDir)
    SplitPath(parentDir,&folder)
    detail := kind="A" ? "Open app" : (kind="D" ? "Folder" : "File") "  ·  " folder
    id := kind ":" dest
    if kind="A" && RegExMatch(name,"i)^(Zen|Zed|Obsidian|Docker Desktop|Git Bash|Task Manager)$")
        id := "action:" name
    return {title:name,detail:detail,run:OpenItem.Bind(dest,kind),path:dest,kind:kind,fid:id}
}
SetKeys(items) {
    for it in items {
        if !it.HasOwnProp("fid")
            it.fid := "action:" it.title
    }
}
UsageScore(stat) {
    if stat.pin
        return 1000000000-stat.pin
    days := Max(0,DateDiff(A_NowUTC,stat.when,"Days"))
    return Round(10000*Min(stat.hits,500)/(1+days/14))
}
Learn(it, toggle:=false) {
    global usage,changed
    if !it.HasOwnProp("fid")
        return
    key := it.fid
    if !toggle && (it.title="Shut down" || it.title="Restart")
        return
    if !usage.Has(key) {
        saved := SubStr(key,1,7)="action:" ? 0 : CatalogRow(it.kind,it.title,it.path)
        usage[key] := {hits:0,when:A_NowUTC,pin:0,saved:saved}
    }
    stat := usage[key]
    if toggle {
        last := 0
        for k,r in usage
            last := Max(last,r.pin)
        stat.pin := stat.pin ? 0 : last+1
        if !stat.pin && !stat.hits
            usage.Delete(key)
    } else {
        stat.hits := Min(99999999,stat.hits+1)
        stat.when := A_NowUTC
    }
    if usage.Count>80 {
        lowest := 1000000000, victim := ""
        for k,r in usage {
            if r.pin || k=key
                continue
            value := UsageScore(r)
            if value<lowest
                lowest := value,victim := k
        }
        if victim!=""
            usage.Delete(victim)
    }
    changed := true
    SetTimer(FlushUsage,-180)
}
HomeRank(items,universal) {
    global usage
    SetKeys(items)
    if universal {
        for key,stat in usage {
            if stat.saved
                items.Push(stat.saved)
        }
    }
    return Rank(items,"")
}
Rank(items,q) {
    global usage
    out := [],weights := [],seen := Map()
    seen.CaseSense := "Off"
    for it in items {
        weight := 0
        if it.HasOwnProp("fid") {
            key := it.fid
            if seen.Has(key)
                continue
            seen[key] := true
            if it.detail="Open app" || it.title="Task Manager" {
                appKey := "app|" it.title
                if seen.Has(appKey)
                    continue
                seen[appKey] := true
            }
            if usage.Has(key) {
                stat := usage[key]
                it.star := stat.pin>0
                weight := UsageScore(stat)
                ; Avoid boosting loose subsequence matches over a clear query.
                if q!="" && !InStr(it.title,q) && !InStr(it.detail,q) && !it.star
                    weight := 0
            } else
                it.star := false
        }
        if q!="" && (it.title=q || (it.HasOwnProp("alias") && InStr(" " it.alias " "," " q " ")))
            weight += 2000000000
        if weight=0 || !out.Length || weights[-1]>=weight {
            out.Push(it),weights.Push(weight)
            continue
        }
        at := 1
        while at<=weights.Length && weights[at]>=weight
            at++
        weights.InsertAt(at,weight),out.InsertAt(at,it)
    }
    return out
}
ToggleFavorite(*) {
    global results,cursor,section,submenu
    if small {
        ExpandHome()
        return
    }
    if !results.Length
        return
    if submenu {
        for it in results {
            if it.HasOwnProp("toggle") {
                MarkFavorite(it.toggle)
                return
            }
        }
        return
    }
    MarkFavorite(results[cursor])
}
MarkFavorite(it) {
    global usage,section,submenu,searchBox,cursor,first,results,visibleCount
    if !it.HasOwnProp("fid") {
        Notice("Choose an app, action, file or folder to pin.")
        return
    }
    if submenu
        GoBack()
    Learn(it,true)
    Refresh(false)
    for index,entry in results {
        if entry.HasOwnProp("fid") && entry.fid=it.fid {
            cursor := index,first := Max(1,index-visibleCount+1)
            break
        }
    }
    Paint()
    searchBox.Focus()
}

; The main HWND and its native edit stay in charge of keyboard input.
; The non-activating owner supplies the material behind the panel.
InitMaterial() {
    global panel,glass,material
    global edge,drawEdge,drawApp,frost,resizeBackdrop
    edge.Show("Hide w1 h1")
    edge.Opt("+Owner" glass.Hwnd)
    libH := DllCall("LoadLibraryW","Str",A_ScriptDir "\JumpEdge.dll","Ptr")
    if libH {
        drawApp := DllCall("GetProcAddress","Ptr",libH,"AStr","AppIcon","Ptr")
        OnMessage(0x805B,IconsReady)
    }
    if libH
        drawEdge := DllCall("GetProcAddress","Ptr",libH,"AStr","DrawGlass","Ptr")
    startBackdrop := libH ? DllCall("GetProcAddress","Ptr",libH,"AStr","StartFrost","Ptr") : 0
    if !startBackdrop
        glass.Opt("-E0x200000")
    glass.BackColor := "242530"
    glass.Show("Hide w1 h1")
    panel.Opt("+Owner" edge.Hwnd)
    for id in [panel.Hwnd,glass.Hwnd] {
        try DllCall("dwmapi\DwmSetWindowAttribute","Ptr",id,"UInt",3,"Int*",1,"UInt",4)
        try DllCall("dwmapi\DwmSetWindowAttribute","Ptr",id,"UInt",20,"Int*",1,"UInt",4)
    }
    if !RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","EnableTransparency",1)
        return
    if startBackdrop {
        status := DllCall(startBackdrop,"Ptr",glass.Hwnd,"Int")
        if status>0 {
            resizeBackdrop := DllCall("GetProcAddress","Ptr",libH,"AStr","ResizeFrost","Ptr")
            OnExit(ReleaseBackdrop)
            WinSetTransparent(192,panel.Hwnd)
            material := frost := true
            return
        }
        glass.Opt("-E0x200000")
    }
    accent := Buffer(16,0), attr := Buffer(24,0)
    NumPut("Int",3,"Int",0,"UInt",0,accent)
    NumPut("Int",19,attr)
    NumPut("Ptr",accent.Ptr,"UPtr",16,attr,8)
    try {
        if DllCall("user32\SetWindowCompositionAttribute","Ptr",glass.Hwnd,"Ptr",attr) {
            WinSetTransparent(235,panel.Hwnd)
            material := true
        }
    }
}
ReleaseBackdrop(*) {
    if frost
        DllCall(A_ScriptDir "\JumpEdge.dll\StopFrost")
}
ShapeSpot(id,w,h,d) {
    region := DllCall("gdi32\CreateRoundRectRgn","Int",0,"Int",0,"Int",w+1,"Int",h+1,"Int",d,"Int",d,"Ptr")
    if region && !DllCall("SetWindowRgn","Ptr",id,"Ptr",region,"Int",1)
        DllCall("gdi32\DeleteObject","Ptr",region)
}
PlaceGlass(x,y) {
    global glass,material
    inset := frost ? 0 : DP(6)
    if material
        DllCall("SetWindowPos","Ptr",glass.Hwnd,"Ptr",0,"Int",x+inset,"Int",y+inset,"Int",0,"Int",0,"UInt",0x51)
    if drawEdge
        DllCall("SetWindowPos","Ptr",edge.Hwnd,"Ptr",0,"Int",x-DP(32),"Int",y-DP(32),"Int",0,"Int",0,"UInt",0x51)
}
MoreItems(*) {
    global first,visibleCount,results,cursor
    if first+visibleCount<=results.Length {
        first := Min(first+visibleCount,Max(1,results.Length-visibleCount+1))
        cursor := first
        Paint()
    }
    searchBox.Focus()
}
Classify(it) {
    if it.HasOwnProp("site")
        return "Websites"
    if it.HasOwnProp("kind") {
        switch it.kind {
            case "D": return "Folders"
            case "A": return "Applications"
            case "F": return "Files"
        }
    }
    return it.HasOwnProp("win")?"Windows":"Actions"
}
LayoutSpot() {
    global panel,results,first,visibleCount,small,section,submenu,headers,rowSizes,lines,scrollMark
    static previous := "", thumb := ""
    if small {
        SizeSpot(58,true)
        return
    }
    count := Min(visibleCount,results.Length-first+1)
    grouped := section=1 && !submenu
    label := submenu ? "Quick Actions" : ["Suggestions","Local Ports","Actions","Clipboard History","System Monitor"][section]
    more := first+count<=results.Length
    label2 := ""
    if grouped && count>5 {
        label2 := Classify(results[first+5])
        if count=7 && Classify(results[first+6])!=label2
            label2 := "More Results"
    }
    signature := count "/" label "/" label2 "/" more
    if previous!=signature {
        previous := signature
        y := 72
        Loop count {
            i := A_Index
            if i=2 || (i=6 && grouped) {
                hdr := headers[i=2?1:2]
                y += i=2?17:11
                hdr.title.Text := i=2?label:label2
                hdr.title.Move(15,y)
                hdr.rule.Move(15,y+29)
                hdr.more.Move(506,y)
                hdr.title.Visible := hdr.rule.Visible := true
                hdr.more.Visible := more && (i=6 || !grouped)
                y += 35
            }
            rh := i=1?66:grouped?(i>=6?60:33):44
            if rowSizes[i][1]!=y || rowSizes[i][2]!=rh {
                rowSizes[i] := [y,rh]
                lines[i].Move(14,y,638,rh)
            }
            y += rh
        }
        for i,hdr in headers
            if (i=1 && count<2) || (i=2 && (count<6 || !grouped))
                hdr.title.Visible := hdr.rule.Visible := hdr.more.Visible := false
        fullH := Max(y,115)+13
        headers[1].at := fullH
    }
    fullH := headers[1].at
    SizeSpot(fullH,false)
    pos := results.Length "/" first "/" fullH
    if thumb!=pos {
        thumb := pos
        if results.Length>visibleCount {
            length := Min(85,Max(28,Round((fullH-78)*visibleCount/results.Length)))
            top := 61+Round((fullH-78-length)*(first-1)/(results.Length-visibleCount))
            scrollMark.Move(656,top,9,length)
            scrollMark.Visible := true
        } else
            scrollMark.Visible := false
    }
}
SizeSpot(h,compact) {
    global spotH,panel,material,glass
    if spotH=h
        return
    spotH := h
    w := DP(666), px := DP(h), d := DP(compact?38:34)
    if drawEdge
        DllCall(drawEdge,"Ptr",edge.Hwnd,"Int",w,"Int",px,"Int",DP(32),"Int",d,"Int")
    if material {
        inset := frost ? 0 : DP(6)
        if frost
            DllCall(resizeBackdrop,"Int",w,"Int",px,"Int",d,"Int")
        DllCall("SetWindowPos","Ptr",glass.Hwnd,"Ptr",0,"Int",0,"Int",0,"Int",w-2*inset,"Int",px-2*inset,"UInt",0x16)
    }
    DllCall("SetWindowPos","Ptr",panel.Hwnd,"Ptr",0,"Int",0,"Int",0,"Int",w,"Int",px,"UInt",0x16)
    ; Keep the binary GDI clip inside the antialiased outer frame.
    if drawEdge {
        clip := DllCall("gdi32\CreateRoundRectRgn","Int",2,"Int",2,"Int",w-1,"Int",px-1,"Int",d-4,"Int",d-4,"Ptr")
        if clip && !DllCall("SetWindowRgn","Ptr",panel.Hwnd,"Ptr",clip,"Int",1)
            DllCall("gdi32\DeleteObject","Ptr",clip)
    } else
        ShapeSpot(panel.Hwnd,w,px,d)
}

ExpandHome(*) {
    global small,shown,searchBox,results,cursor,first
    if small && shown {
        small := false
        cursor := 1,first := 1
        Paint()
    }
    searchBox.Focus()
}
ChooseScope(n,*) {
    global section,small,shown,searchBox
    if n=1 && section=1 && small {
        ExpandHome()
        return
    }
    ChangeTab(n)
    if shown
        searchBox.Focus()
}
SearchClick(wp,lp,msg,hwnd) {
    global small,searchBox,shown
    if shown && small && hwnd=searchBox.Hwnd
        ExpandHome()
}
SpotHover(wp,lp,msg,hwnd) {
    global uiParts,hovered,shown
    if !shown
        return
    if !toolbar {
        MouseGetPos(&mx,&my)
        WinGetPos(&px,&py,,,panel.Hwnd)
        if my<py+DP(58) && mx>=px && mx<px+DP(666)
            ToolbarShow(true)
    }
    next := uiParts.Has(hwnd) && (uiParts[hwnd].kind="tab" || uiParts[hwnd].kind="close") ? hwnd : 0
    if next=hovered
        return
    ResetHover()
    if !next
        return
    hovered := next
    DllCall("InvalidateRect","Ptr",next,"Ptr",0,"Int",0)
    track := Buffer(24,0)
    NumPut("UInt",24,"UInt",2,"Ptr",next,track)
    DllCall("TrackMouseEvent","Ptr",track)
    SetTimer(ScopeTip,-430)
}
ScopeLeave(wp,lp,msg,hwnd) {
    global hovered
    if hwnd=hovered
        ResetHover()
}
ResetHover(*) {
    global hovered
    if !hovered
        return
    old := hovered,hovered := 0
    SetTimer(ScopeTip,0)
    ToolTip(,,,4)
    DllCall("InvalidateRect","Ptr",old,"Ptr",0,"Int",0)
}
ScopeTip() {
    global hovered,shown,uiParts
    if !shown || !hovered
        return
    info := uiParts[hovered]
    WinGetPos(&x,&y,&w,&h,hovered)
    ToolTip(info.label "   " (info.index ? "Ctrl+" info.index : "Esc"),x-15,y+h+4,4)
}
ToolbarShow(on) {
    global toolbar,tabs,searchBox,hintLabel
    if toolbar=on
        return
    toolbar := on
    if on {
        searchBox.Move(,,414)
        hintLabel.Move(,,408)
    }
    for i,tab in tabs
        if i>1
            tab.Visible := on
    if !on {
        searchBox.Move(,,588)
        hintLabel.Move(,,582)
    }
    if hintLabel.Visible
        hintLabel.Redraw()
    SetTimer(WatchToolbar,on?110:0)
}
WatchToolbar() {
    global panel,shown
    MouseGetPos(&mx,&my)
    WinGetPos(&px,&py,,,panel.Hwnd)
    if !shown || my<py || my>py+DP(58) || mx<px || mx>px+DP(666) {
        ResetHover()
        ToolbarShow(false)
    }
}
DrawScope(piece,h) {
    global section,hovered
    i := piece.index,over := hovered=h
    if i=1 {
        Ink(Chr(0xE721),"lens",over?0xFFFFFF:0xC7CAD4,1,0,38,50,1)
        return
    }
    if over || section=i
        Box(2,3,32,32,10,over?0x525460:0x434551)
    glyph := i? [0,0xE774,0xE945,0xE77F,0xE9D9][i]:0xE711
    Ink(Chr(glyph),i?"scope":"close",over||section=i?0xFFFFFF:0xCDD0DA,0,0,36,38,1)
}


; Website shortcuts are local data, separate from the usage log.
SiteKey(name) {
    return StrLower(Trim(RegExReplace(name,"\h+"," ")))
}

ParseSites(raw) {
    byName := Map()
    loop parse raw, Chr(10), Chr(13) {
        line := Trim(A_LoopField)
        if line=""
            continue
        pos := InStr(line,"=")
        key := pos ? SiteKey(SubStr(line,1,pos-1)) : ""
        url := Trim(SubStr(line,pos+1))
        if !key || StrLen(key)>64 || RegExMatch(key,"[\x00-\x1f\x7f]") || key="aliases"
            throw Error("Line " A_Index " needs a name of 1–64 characters. The name 'aliases' is reserved.")
        if byName.Has(key)
            throw Error("Line " A_Index " repeats the shortcut '" key "'. Choose another name.")
        if StrLen(url)>2048 || !RegExMatch(url,'^https?://([A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?|\[[a-fA-F0-9:]+\])(?::([0-9]{1,5}))?(?:[/?#][^\s\x00-\x1f\x7f"\\<>]*)?\z',&parts)
            throw Error("Line " A_Index " needs a full http:// or https:// address without spaces.")
        if InStr(parts[1],"..") || (parts[2]!="" && (Integer(parts[2])>65535 || Integer(parts[2])=0))
            throw Error("Check the hostname or port on line " A_Index ".")
        byName[key] := {title:key, site:url, detail:url, alias:parts[1], fid:"action:web:" key, run:OpenSite.Bind(url)}
    }
    return byName
}

SiteSource() {
    global siteFile,testing
    return !testing && FileExist(siteFile) ? siteFile : A_ScriptDir "\web-aliases.default.txt"
}

LoadSites() {
    global siteFile,sites
    if FileExist(SiteSource()) {
        try sites := ParseSites(FileRead(SiteSource(),"UTF-8"))
        catch Error as err
            Notice("Type aliases in WinJump to fix your shortcuts. " err.Message)
    }
}

PrioritizeSite(rows,q) {
    global sites,siteSettings
    key := SiteKey(q)
    if !sites.Has(key) && key!="aliases"
        return rows
    top := key="aliases" ? siteSettings : sites[key]
    for i,it in rows {
        if it=top {
            rows.RemoveAt(i)
            break
        }
    }
    rows.InsertAt(1,top)
    return rows
}

OpenSite(url) {
    if !FileExist("C:\Program Files\Zen Browser\zen.exe") {
        Run(url)
        return
    }
    helper := A_ScriptDir "\WinJumpZen.exe"
    Run('"' helper '" "' url '"',,,&pid)
    DllCall("AllowSetForegroundWindow","UInt",pid)
    ; Check only this launch, without blocking WinJump or saving any URLs.
    h := DllCall("OpenProcess","UInt",0x1000,"Int",0,"UInt",pid,"Ptr")
    if h
        SetTimer(ZenStatus.Bind(h,8),-700)
}

ZenStatus(h,tries) {
    code := 0
    if DllCall("GetExitCodeProcess","Ptr",h,"UInt*",&code) && code=259 && tries>0 {
        SetTimer(ZenStatus.Bind(h,tries-1),-500)
        return
    }
    DllCall("CloseHandle","Ptr",h)
    if code=4
        Notice("Zen was busy. Try the shortcut again.")
}

EditSites(key:="",*) {
    global siteGui,siteText,siteFile,siteStatus,shown
    if shown
        Dismiss()
    if siteGui {
        WinActivate(siteGui.Hwnd)
        return
    }
    raw := FileRead(SiteSource(),"UTF-8")
    g := Gui("-MaximizeBox -MinimizeBox","Website aliases  ·  WinJump")
    g.BackColor := "20212B"
    g.SetFont("s15 cFFFFFF","Inter Medium")
    g.AddText("x22 y18 w580 h31","Website aliases")
    g.SetFont("s10 cD5D9E4","Inter")
    g.AddText("x22 y56 w585 h26","One per line, like  work = https://example.com/    ·    Remove a line to delete it.")
    g.SetFont("s11 cFFFFFF","Consolas")
    siteText := g.AddEdit("x22 y87 w590 h326 -Wrap +HScroll +WantReturn Limit1048576 Background303240",raw)
    g.SetFont("s10 cD5D9E4","Inter")
    siteStatus := g.AddText("x22 y425 w590 h38","Press Ctrl + S to save. Your changes take effect immediately.")
    g.AddButton("x402 y468 w98 h32","Cancel").OnEvent("Click",CloseSites)
    g.AddButton("x510 y468 w102 h32","Save").OnEvent("Click",SaveSites)
    g.OnEvent("Close",CloseSites)
    g.OnEvent("Escape",CloseSites)
    DllCall("dwmapi\DwmSetWindowAttribute","Ptr",g.Hwnd,"UInt",20,"Int*",1,"UInt",4)
    siteGui := g
    g.Show("w634 h520")
    siteText.Focus()
    row := 0
    if key!="" {
        loop parse raw, Chr(10), Chr(13) {
            if SiteKey(StrSplit(A_LoopField,"=")[1])=key {
                row := A_Index
                break
            }
        }
    }
    if row {
        start := SendMessage(0xBB,row-1,0,siteText)
        SendMessage(0xB1,start,start+SendMessage(0xC1,start,0,siteText),siteText)
    } else
        SendMessage(0xB1,0x7FFFFFFF,0x7FFFFFFF,siteText)
    SendMessage(0xB7,0,0,siteText)
}

CloseSites(*) {
    global siteGui,siteText,siteStatus
    if siteGui
        siteGui.Destroy()
    siteGui := 0, siteText := 0, siteStatus := 0
}

SaveSites(*) {
    global siteText,siteFile,sites,siteStatus,shown,submenu
    raw := siteText.Value
    temp := siteFile "." ProcessExist() ".tmp"
    try {
        updated := ParseSites(raw)
        SplitPath(siteFile,,&folder)
        DirCreate(folder)
        f := FileOpen(temp,"w","UTF-8-RAW")
        try {
            if f.Write(raw)!=StrPut(raw,"UTF-8")-1
                throw Error("Could not write the full list.")
        } finally
            f.Close()
        FileMove(temp,siteFile,1)
    } catch Error as err {
        try FileDelete(temp)
        siteStatus.Opt("cFFA89F")
        siteStatus.Text := err.Message
        siteText.Focus()
        return
    }
    sites := updated
    CloseSites()
    if shown {
        if submenu
            GoBack()
        Refresh(false)
    }
    Notice("Saved " sites.Count " website shortcuts")
}
