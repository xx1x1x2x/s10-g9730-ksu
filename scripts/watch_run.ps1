param([Parameter(Mandatory=$true)][string]$RunId)
$ErrorActionPreference = 'Stop'
$t = ("protocol=https`nhost=github.com`n`n" | git credential fill 2>$null) -split "`n" | Where-Object {$_ -like 'password=*'} | ForEach-Object { $_.Substring(9) }
$h = @{Authorization="token $t"; Accept='application/vnd.github+json'; 'User-Agent'='s10-ksu'}
$repo = 'xx1x1x2x/s10-g9730-ksu'
$id = [long]$RunId
$out = 'D:\S10-KSU\out'
New-Item -ItemType Directory -Force -Path $out | Out-Null

$deadline = (Get-Date).AddMinutes(140)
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
} catch {
    Write-Output "LOG DOWNLOAD ERR: $($_.Exception.Message)"
}

try {
    $a = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/actions/runs/$id/artifacts" -Headers $h -TimeoutSec 60
    foreach ($x in $a.artifacts) {
        Write-Output "ARTIFACT: $($x.name) size=$($x.size_in_bytes) expired=$($x.expired) id=$($x.id)"
        $dl = "$out\artifact-$($x.id).zip"
        Invoke-WebRequest -Uri "https://api.github.com/repos/$repo/actions/artifacts/$($x.id)/zip" -Headers $h -OutFile $dl -TimeoutSec 600
        Write-Output "ARTIFACT SAVED: $dl ($([math]::Round((Get-Item $dl).Length/1MB,1)) MB)"
    }
} catch { Write-Output "ARTIFACT ERR: $($_.Exception.Message)" }
