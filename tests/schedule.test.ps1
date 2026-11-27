$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\Common.ps1')
$total = 0
foreach ($enabled in @($true,$false)) {
    foreach ($periodic in @($true,$false)) {
        foreach ($minutes in @(1,10,1440)) {
            $s = @{enabled=$enabled;periodic=$periodic;intervalMinutes=$minutes;node=(Get-Process -Id $PID).Path}
            Assert-Preferences $s
            $xml = [xml](New-TaskXml $s 'C:\Example & Space\App' 'S-1-5-21-123')
            $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
            $ns.AddNamespace('t','http://schemas.microsoft.com/windows/2004/02/mit/task')
            if ($xml.SelectNodes('//t:LogonTrigger',$ns).Count -ne 1) { throw 'Missing sign-in trigger.' }
            $timer = $xml.SelectNodes('//t:TimeTrigger',$ns)
            if ($timer.Count -ne [int]$periodic) { throw 'Periodic trigger mismatch.' }
            if ($periodic -and $timer[0].Repetition.Interval -ne "PT${minutes}M") { throw 'Interval mismatch.' }
            if ($xml.Task.Settings.Enabled -ne $enabled.ToString().ToLowerInvariant()) { throw 'Enabled mismatch.' }
            if ($xml.Task.Actions.Exec.WorkingDirectory -ne 'C:\Example & Space\App') { throw 'Path escaping mismatch.' }
            if ($xml.Task.Actions.Exec.Command -notlike '*wscript.exe') { throw 'Hidden host missing.' }
            $total++
        }
    }
}
foreach ($bad in @(-1,0,1441,'1.5','abc')) {
    $rejected = $false
    try { Assert-Preferences @{enabled=$true;periodic=$true;intervalMinutes=$bad;node=(Get-Process -Id $PID).Path} }
    catch { $rejected = $true }
    if (-not $rejected) { throw 'Invalid interval accepted.' }
}
Write-Output "PASS: $total schedule combinations, path escaping, hidden host, and invalid intervals. No task installed."
