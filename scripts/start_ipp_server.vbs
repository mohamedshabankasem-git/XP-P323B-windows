Option Explicit

Dim shell, fso, exePath, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

If WScript.Arguments.Count < 1 Then
    WScript.Quit 2
End If

exePath = WScript.Arguments(0)
If Not fso.FileExists(exePath) Then
    WScript.Quit 3
End If

command = """" & exePath & """"
shell.CurrentDirectory = fso.GetParentFolderName(exePath)
shell.Run command, 0, False
