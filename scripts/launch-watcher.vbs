Option Explicit
Dim shell, fso, scriptDir, psScript, port, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psScript = fso.BuildPath(scriptDir, "watch.ps1")
port = "9335"
If WScript.Arguments.Count > 0 Then port = WScript.Arguments(0)
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File """ & psScript & """ -Port " & port
shell.Run command, 0, False
