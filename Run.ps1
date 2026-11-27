param([switch]$CheckOnly)
. (Join-Path $PSScriptRoot 'Common.ps1')
$env:NODE_USE_ENV_PROXY = '0'
$log = Join-Path $script:DataDir 'status.log'
$process = $null
try {
    $settings = Read-Preferences
    if (-not $settings) { throw 'Missing settings.' }
    Assert-Preferences $settings
    if (-not $CheckOnly -and -not $settings.enabled) { exit 0 }
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $settings.node
    $start.Arguments = '"' + (Join-Path $PSScriptRoot 'login.cjs') + '"'
    if ($CheckOnly) { $start.Arguments += ' --check' }
    $start.EnvironmentVariables['BUAA_AUTOLOGIN_DATA'] = $script:DataDir
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $start
    if (-not $CheckOnly) {
        $credential = Import-Clixml -LiteralPath (Join-Path $script:DataDir 'credential.xml')
        $payload = @{username=$credential.UserName;password=$credential.GetNetworkCredential().Password} | ConvertTo-Json -Compress
    }
    [void]$process.Start()
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    if (-not $CheckOnly) {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
        $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        [Array]::Clear($bytes, 0, $bytes.Length)
        $payload = $null
    }
    $process.StandardInput.Close()
    if (-not $process.WaitForExit(75000)) { $process.Kill(); throw 'Worker timed out.' }
    $output = $stdout.GetAwaiter().GetResult().Trim()
    [void]$stderr.GetAwaiter().GetResult()
    $code = $process.ExitCode
    if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 131072) { Clear-Content -LiteralPath $log }
    Add-Content -LiteralPath $log -Value ('{0:s} {1}' -f (Get-Date),$output)
    Write-Output $output
    exit $code
} catch {
    if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null }
    $message = 'LOCAL_ERROR: check Node.js, local credentials, and settings; rerun Setup.cmd if needed.'
    Add-Content -LiteralPath $log -Value ('{0:s} {1}' -f (Get-Date),$message)
    Write-Output $message
    exit 1
} finally {
    if ($process) { $process.Dispose() }
}
