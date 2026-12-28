#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
if A_Args.Length != 2
    ExitApp()
parentId := Integer(A_Args[1])
panelId := Integer(A_Args[2])
appFile := A_ScriptDir "\WinJump.ahk"
DetectHiddenWindows(true)
if !ValidParent()
    ExitApp()
missed := 0
Hotkey("^!Backspace", Recover)
SetTimer(CheckPanel, 1000)

ValidParent() {
    global parentId,panelId,appFile
    try {
        return WinGetPID(panelId) = parentId && WinGetClass(panelId) = "AutoHotkeyGUI"
            && WinGetTitle(panelId) = "WinJump"
            && ProcessGetPath(parentId) = A_AhkPath
            && WinExist(appFile " - AutoHotkey ahk_class AutoHotkey ahk_pid " parentId)
    }
    return false
}
CheckPanel() {
    global missed,panelId
    if !ValidParent()
        ExitApp()
    if !DllCall("IsWindowVisible","Ptr",panelId) {
        missed := 0
        return
    }
    ok := DllCall("SendMessageTimeoutW","Ptr",panelId,"UInt",0,"Ptr",0,"Ptr",0,"UInt",2,"UInt",500,"Ptr",0,"Ptr")
    missed := ok ? 0 : missed+1
    if missed >= 5
        Recover()
}
Recover(*) {
    global parentId,appFile
    Critical()
    if !ValidParent()
        ExitApp()
    SetTimer(CheckPanel,0)
    Hotkey("^!Backspace","Off")
    ProcessClose(parentId)
    ProcessWaitClose(parentId,2)
    if !ProcessExist(parentId)
        Run('"' A_AhkPath '" "' appFile '"',A_ScriptDir,"Hide")
    ExitApp()
}
