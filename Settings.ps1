. (Join-Path $PSScriptRoot 'Common.ps1')
$current = Read-Preferences
if (-not $current) { throw 'Run Setup.cmd first.' }
$next = Read-Schedule $current
$next.node = $current.node
$next.schemaVersion = 1
Save-Preferences $next
Write-Host ('Saved: enabled={0}; periodic={1}; interval={2} minutes.' -f $next.enabled,$next.periodic,$next.intervalMinutes) -ForegroundColor Green
Write-Host 'No credentials changed. A previous authentication-error pause remains until Setup.cmd is rerun.'
