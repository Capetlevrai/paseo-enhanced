Option Explicit

Dim sh, fso, target, paseoExe, reqDir, reqPath, tmpPath, jsonBody, isRunning
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

paseoExe = "__PASEO_EXE_PATH__"
If Not fso.FileExists(paseoExe) Then
    MsgBox "Paseo.exe est introuvable : " & paseoExe, vbExclamation, "Ouvrir dans Paseo"
    WScript.Quit 1
End If

If WScript.Arguments.Count > 0 Then
    target = Trim(WScript.Arguments(0))
    Do While Left(target, 1) = """"
        target = Mid(target, 2)
    Loop
    Do While Right(target, 1) = """"
        target = Left(target, Len(target) - 1)
    Loop
    If Len(target) > 3 And Right(target, 1) = "\" Then
        target = Left(target, Len(target) - 1)
    End If
End If

Function JsonEscape(s)
    Dim r
    r = Replace(s, "\", "\\")
    r = Replace(r, """", "\""")
    JsonEscape = r
End Function

Sub WriteUtf8File(filePath, content)
    Dim st
    Set st = CreateObject("ADODB.Stream")
    st.Type = 2
    st.Charset = "utf-8"
    st.Open
    st.WriteText content
    st.SaveToFile filePath, 2
    st.Close
End Sub

Function IsPaseoRunning()
    Dim wmi, procs
    On Error Resume Next
    Set wmi = GetObject("winmgmts:\\.\root\cimv2")
    Set procs = wmi.ExecQuery("SELECT ProcessId FROM Win32_Process WHERE Name='Paseo.exe'")
    IsPaseoRunning = (procs.Count > 0)
    On Error GoTo 0
End Function

If target <> "" Then
    reqDir = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\paseo-context-menu"
    If Not fso.FolderExists(reqDir) Then fso.CreateFolder reqDir
    reqPath = reqDir & "\open-request.json"
    tmpPath = reqDir & "\open-request.tmp"
    jsonBody = "{""path"":""" & JsonEscape(target) & """}"
    WriteUtf8File tmpPath, jsonBody
    If fso.FileExists(reqPath) Then fso.DeleteFile reqPath, True
    fso.MoveFile tmpPath, reqPath
End If

isRunning = IsPaseoRunning()
If isRunning Then
    ' Focus the existing Paseo window; paseo-quick-chat picks up open-request.json in ~200-400 ms
    sh.AppActivate "Paseo"
Else
    ' Cold start Paseo without the buggy open-project CLI race; plugin opens the workspace once connected
    sh.Run """" & paseoExe & """", 1, False
End If
