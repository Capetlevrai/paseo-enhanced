Option Explicit

Dim sh, fso, target, paseoExe, cmd
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

paseoExe = "__PASEO_EXE_PATH__"
If Not fso.FileExists(paseoExe) Then
    MsgBox "Paseo.exe est introuvable : " & paseoExe, vbExclamation, "Ouvrir dans Paseo"
    WScript.Quit 1
End If

If WScript.Arguments.Count > 0 Then
    target = Trim(WScript.Arguments(0))
    ' Strip any stray surrounding quotes from Explorer (%1 / %V)
    Do While Left(target, 1) = """"
        target = Mid(target, 2)
    Loop
    Do While Right(target, 1) = """"
        target = Left(target, Len(target) - 1)
    Loop
    ' Normalize trailing backslash so C:\ does not escape the closing quote in argv
    If Len(target) = 3 And Right(target, 2) = ":\" Then
        target = target & "."
    ElseIf Len(target) > 3 And Right(target, 1) = "\" Then
        target = Left(target, Len(target) - 1)
    End If
End If

If target <> "" Then
    cmd = """" & paseoExe & """ """ & target & """"
Else
    cmd = """" & paseoExe & """"
End If

sh.Run cmd, 1, False
