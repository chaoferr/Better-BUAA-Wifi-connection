. (Join-Path $PSScriptRoot 'Common.ps1')
Write-Host 'BUAA AutoLogin setup' -ForegroundColor Cyan
Write-Host 'Credentials stay encrypted on this PC. Never submit them to GitHub or chat.'
$node = Find-Node
$folder = Get-OwnedTaskFolder
$username = (Read-Host 'Campus username').Trim()
if (-not $username) { throw 'Username is required.' }
$password = Read-Host 'Campus password (hidden)' -AsSecureString
if ($password.Length -eq 0) { throw 'Password is required.' }
$preferences = Read-Schedule (Read-Preferences)
$preferences.node = $node
$preferences.schemaVersion = 1
$credential = New-Object System.Management.Automation.PSCredential($username, $password)
New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
$credential | Export-Clixml -LiteralPath (Join-Path $script:DataDir 'credential.xml')
Save-Preferences $preferences
$pause = Join-Path $script:DataDir 'auth-paused.txt'
if (Test-Path -LiteralPath $pause) { Remove-Item -LiteralPath $pause }
Write-Host 'Saved. Change options anytime with Settings.cmd.' -ForegroundColor Green
Write-Host 'No network login was attempted during setup. Run CheckNow.cmd to test.'
Write-Host ('Private data/logs: ' + $script:DataDir)
