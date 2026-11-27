. (Join-Path $PSScriptRoot 'Common.ps1')
$folder = Get-OwnedTaskFolder
$existing = @($folder.GetTasks(1)) | Where-Object { $_.Name -eq $script:TaskName } | Select-Object -First 1
if ($existing) { $existing.Stop(0); $folder.DeleteTask($script:TaskName,0) }
foreach ($name in @('credential.xml','settings.json','auth-paused.txt','status.log')) {
    $path = Join-Path $script:DataDir $name
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
}
Write-Host 'Task and private data removed. Source files were kept.' -ForegroundColor Green
