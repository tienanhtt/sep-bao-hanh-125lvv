Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")
appDir = fso.GetParentFolderName(WScript.ScriptFullName)
nodeExe = "C:\Program Files\nodejs\node.exe"
If Not fso.FileExists(nodeExe) Then nodeExe = "node.exe"

' Start local Node server silently if port 8787 is not already listening
Set http = CreateObject("MSXML2.XMLHTTP")
serverUp = False
On Error Resume Next
http.Open "GET", "http://127.0.0.1:8787/api/state", False
http.Send
If Err.Number = 0 And http.Status = 200 Then serverUp = True
On Error GoTo 0

If Not serverUp Then
  shell.Run """" & nodeExe & """ """ & appDir & "\server.js""", 0, False
  For i = 1 To 12
    WScript.Sleep 400
    On Error Resume Next
    http.Open "GET", "http://127.0.0.1:8787/api/state", False
    http.Send
    If Err.Number = 0 And http.Status = 200 Then
      serverUp = True
      On Error GoTo 0
      Exit For
    End If
    Err.Clear
    On Error GoTo 0
  Next
End If

' Open standalone desktop window via Edge App Mode (no address bar, no browser tabs)
edge1 = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
edge2 = "C:\Program Files\Microsoft\Edge\Application\msedge.exe"
chrome1 = "C:\Program Files\Google\Chrome\Application\chrome.exe"
browserExe = ""
If fso.FileExists(edge1) Then
  browserExe = edge1
ElseIf fso.FileExists(edge2) Then
  browserExe = edge2
ElseIf fso.FileExists(chrome1) Then
  browserExe = chrome1
End If

If browserExe <> "" Then
  shell.Run """" & browserExe & """ --app=http://127.0.0.1:8787 --window-size=1180,820", 1, False
Else
  shell.Run "http://127.0.0.1:8787", 1, False
End If
