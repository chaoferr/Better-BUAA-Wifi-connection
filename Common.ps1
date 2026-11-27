$ErrorActionPreference = 'Stop'
$script:TaskName = 'BUAA-AutoLogin-CurrentUser'
$script:DataDir = Join-Path $env:LOCALAPPDATA 'BUAA-AutoLogin'

function Read-Preferences {
    $path = Join-Path $script:DataDir 'settings.json'
    if (Test-Path -LiteralPath $path) { return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json) }
    return $null
}

function Assert-Preferences($Settings) {
    if ($Settings.enabled -isnot [bool] -or $Settings.periodic -isnot [bool]) { throw 'Invalid enabled/periodic settings.' }
    $value = 0
    if (-not [int]::TryParse([string]$Settings.intervalMinutes, [ref]$value) -or $value -lt 1 -or $value -gt 1440) {
        throw 'Interval must be a whole number from 1 to 1440 minutes.'
    }
    if (-not (Test-Path -LiteralPath $Settings.node -PathType Leaf)) { throw 'Node.js path no longer exists. Run Setup.cmd.' }
}

function Find-Node {
    $command = Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) { throw 'Install Node.js 22+ from https://nodejs.org/, reopen the terminal, then run Setup.cmd.' }
    $script:LASTEXITCODE = 0
    $output = @(& $command.Source --version)
    $code = $LASTEXITCODE
    $version = [regex]::Match(($output -join "`n").Trim(), '^v(\d+)\.')
    if ($code -ne 0 -or -not $version.Success -or [int]$version.Groups[1].Value -lt 22) {
        throw 'A working Node.js 22+ installation is required.'
    }
    return $command.Source
}

function Read-YesNo([string]$Prompt, [bool]$Default) {
    $suffix = if ($Default) { '[Y/n]' } else { '[y/N]' }
    while ($true) {
        $answer = (Read-Host "$Prompt $suffix").Trim()
        if (-not $answer) { return $Default }
        if ($answer -match '^(y|yes)$') { return $true }
        if ($answer -match '^(n|no)$') { return $false }
        Write-Host 'Please enter Y or N.'
    }
}

function Read-Schedule($Current) {
    $enabled = $true; $periodic = $true; $minutes = 10
    if ($null -ne $Current) {
        $enabled = [bool]$Current.enabled
        $periodic = [bool]$Current.periodic
        $minutes = [int]$Current.intervalMinutes
    }
    $enabled = Read-YesNo 'Enable automatic campus login (includes Windows sign-in check)?' $enabled
    if ($enabled) {
        $periodic = Read-YesNo 'Also check periodically after sign-in?' $periodic
        if ($periodic) {
            while ($true) {
                $answer = Read-Host "Check every how many minutes? 1-1440 [$minutes]"
                if (-not $answer.Trim()) { break }
                $value = 0
                if ([int]::TryParse($answer, [ref]$value) -and $value -ge 1 -and $value -le 1440) { $minutes = $value; break }
                Write-Host 'Enter a whole number from 1 to 1440.'
            }
        }
    }
    return @{ enabled=$enabled; periodic=$periodic; intervalMinutes=$minutes }
}

function New-TaskXml($Settings, [string]$Root, [string]$Sid) {
    # XML is built separately so schedule combinations can be tested without installing a task.
    $escape = { param($s) [System.Security.SecurityElement]::Escape([string]$s) }
    $enabledText = ([bool]$Settings.enabled).ToString().ToLowerInvariant()
    $sidXml = & $escape $Sid
    $command = & $escape (Join-Path $env:SystemRoot 'System32\wscript.exe')
    $argsXml = & $escape ('//B //NoLogo "' + (Join-Path $Root 'LaunchHidden.vbs') + '"')
    $rootXml = & $escape $Root
    $timer = ''
    if ($Settings.periodic) {
        $start = (Get-Date).AddMinutes([int]$Settings.intervalMinutes).ToString('yyyy-MM-ddTHH:mm:ss')
        $timer = @"
<TimeTrigger><Repetition><Interval>PT$($Settings.intervalMinutes)M</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition><StartBoundary>$start</StartBoundary><Enabled>true</Enabled></TimeTrigger>
"@
    }
    return @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
<RegistrationInfo><Description>BUAA campus login. Change preferences with Settings.cmd.</Description></RegistrationInfo>
<Triggers><LogonTrigger><Enabled>true</Enabled><UserId>$sidXml</UserId><Delay>PT20S</Delay></LogonTrigger>$timer</Triggers>
<Principals><Principal id="Author"><UserId>$sidXml</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
<Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><StartWhenAvailable>true</StartWhenAvailable><Enabled>$enabledText</Enabled><ExecutionTimeLimit>PT90S</ExecutionTimeLimit></Settings>
<Actions Context="Author"><Exec><Command>$command</Command><Arguments>$argsXml</Arguments><WorkingDirectory>$rootXml</WorkingDirectory></Exec></Actions>
</Task>
"@
}

function Get-OwnedTaskFolder {
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    $folder = $scheduler.GetFolder('\')
    $existing = @($folder.GetTasks(1)) | Where-Object { $_.Name -eq $script:TaskName } | Select-Object -First 1
    if ($existing) {
        $owner = $existing.Definition.Principal.UserId
        if ($owner -match '^S-1-') { $sid = New-Object System.Security.Principal.SecurityIdentifier($owner) }
        else {
            $account = New-Object System.Security.Principal.NTAccount($owner)
            $sid = $account.Translate([System.Security.Principal.SecurityIdentifier])
        }
        if ($sid.Value -ne [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value) {
            throw 'Existing task belongs to another Windows account. Run as its owner.'
        }
    }
    return $folder
}

function Save-Preferences($Settings) {
    Assert-Preferences $Settings
    $folder = Get-OwnedTaskFolder
    $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $xml = New-TaskXml $Settings $PSScriptRoot $sid
    New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
    $path = Join-Path $script:DataDir 'settings.json'
    $old = if (Test-Path -LiteralPath $path) { [System.IO.File]::ReadAllText($path) } else { $null }
    # Write first: a concurrently starting worker sees the new enabled flag immediately.
    $Settings | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding UTF8
    try { $folder.RegisterTask($script:TaskName, $xml, 6, $sid, $null, 3, $null) | Out-Null }
    catch {
        if ($null -ne $old) { [System.IO.File]::WriteAllText($path, $old) }
        else { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
        throw
    }
    if (-not $Settings.enabled) { $folder.GetTask($script:TaskName).Stop(0) }
}
