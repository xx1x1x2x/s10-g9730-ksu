$ErrorActionPreference = 'Stop'
$t = ("protocol=https`nhost=github.com`n`n" | git credential fill 2>$null) -split "`n" | Where-Object {$_ -like 'password=*'} | ForEach-Object { $_.Substring(9) }
$h = @{Authorization="token $t"; Accept='application/vnd.github+json'; 'User-Agent'='s10-ksu'}
$repo = 'xx1x1x2x/s10-g9730-ksu'
$id = 48969185560
$out = 'D:\S10-KSU\out'
New-Item -ItemType Directory -Force -Path $out | Out-Null

$deadline = (Get-Date).AddMinutes(110)
$last = ''
while ((Get-Date) -lt $deadline) {
    $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/actions/runs/$id" -Headers $h -TimeoutSec 60
    $cur = "$($r.status)/$($r.conclusion)"
    if ($cur -ne $last) { Write-Output "$(Get-Date -Format HH:mm:ss) $cur"; $last = $cur }
    if ($r.status -eq 'completed') { break }
    Start-Sleep -Seconds 40
}

$r = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/actions/runs/$id" -Headers $h -TimeoutSec 60
Write-Output "RESULT: status=$($r.status) conclusion=$($r.conclusion) url=$($r.html_url)"

$jobs = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/actions/runs/$id/jobs" -Headers $h -TimeoutSec 60
foreach ($j in $jobs.jobs) {
    Write-Output "JOB: $($j.name) -> $($j.conclusion)"
    foreach ($s in $j.steps) { Write-Output ("   [{0}] {1}" -f $s.conclusion, $s.name) }
}

try {
    Invoke-WebRequest -Uri "https://api.github.com/repos/$repo/actions/runs/$id/logs" -Headers $h -OutFile "$out\run-log.zip" -TimeoutSec 120
    Remove-Item "$out\run-log" -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive "$out\run-log.zip" -DestinationPath "$out\run-log" -Force
    Write-Output "LOGS: $out\run-log"
    Get-ChildItem "$out\run-log" -Recurse -File | ForEach-Object { "   $($_.FullName)  $([math]::Round($_.Length/1KB,1)) KB" }
} catch {
    Write-Output "LOG DOWNLOAD ERR: $($_.Exception.Message)"
}

# list artifacts
try {
    $a = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/actions/runs/$id/artifacts" -Headers $h -TimeoutSec 60
    foreach ($x in $a.artifacts) { Write-Output "ARTIFACT: $($x.name) size=$($x.size_in_bytes) expired=$($x.expired)" }
} catch { Write-Output "ARTIFACT ERR: $($_.Exception.Message)" }
