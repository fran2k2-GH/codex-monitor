Option Explicit
Dim shell, fs, folder, entry, executable, script, quote
Set shell = CreateObject("WScript.Shell")
Set fs = CreateObject("Scripting.FileSystemObject")
script = fs.BuildPath(fs.GetParentFolderName(WScript.ScriptFullName), "codex-monitor.ps1")
quote = Chr(34)
For Each entry In Split(shell.ExpandEnvironmentStrings("%PATH%"), ";")
  folder = Replace(Trim(entry), quote, "")
  If Mid(folder, 2, 2) = ":\" Then
    executable = fs.BuildPath(folder, "pwsh.exe")
    If fs.FileExists(executable) Then
      shell.Run quote & executable & quote & " -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File " & quote & script & quote, 0, False
      WScript.Quit 0
    End If
  End If
Next
MsgBox "Codex Monitor requiere PowerShell 7 en PATH.", vbExclamation, "Codex Monitor"
WScript.Quit 1
