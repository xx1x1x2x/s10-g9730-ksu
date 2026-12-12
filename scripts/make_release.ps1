$ErrorActionPreference = 'Stop'
$repo = 'xx1x1x2x/s10-g9730-ksu'
$zipPath = 'D:\S10-KSU\source\SM-G973U_NA_12_Opensource.zip'
$t = ("protocol=https`nhost=github.com`n`n" | git credential fill 2>$null) -split "`n" | Where-Object {$_ -like 'password=*'} | ForEach-Object { $_.Substring(9) }
if (-not $t) { throw 'no github token' }

$hdr = Join-Path $env:TEMP 'gh_hdr.txt'
@("Authorization: token $t", "Accept: application/vnd.github+json", "User-Agent: s10-ksu") |
    Set-Content -Path $hdr -Encoding ascii
$jsonPath = Join-Path $env:TEMP 'rel_body.json'
@{ tag_name = 'src'; name = 'Kernel source (Samsung OSS)'; body = 'SM-G973U_NA_12_Opensource.zip - Samsung msm-4.14 Android 12 kernel source'; draft = $false; prerelease = $false } |
    ConvertTo-Json -Compress | Set-Content -Path $jsonPath -Encoding ascii

$relJson = curl.exe -sS -X POST -H "@$hdr" -H "Content-Type: application/json" --data-binary "@$jsonPath" "https://api.github.com/repos/$repo/releases"
if ($LASTEXITCODE -ne 0) { throw "curl exit $LASTEXITCODE" }
try { $rel = $relJson | ConvertFrom-Json } catch { throw "bad json: $relJson" }

if (-not $rel.id) {
    # release may already exist
    $relJson = curl.exe -sS -H "@$hdr" "https://api.github.com/repos/$repo/releases/tags/src"
    $rel = $relJson | ConvertFrom-Json
}
if (-not $rel.id) { throw "release create failed: $relJson" }
Write-Output "release id: $($rel.id)  tag: $($rel.tag_name)  url: $($rel.html_url)"

$assetName = 'SM-G973U_NA_12_Opensource.zip'
$existing = @($rel.assets | Where-Object { $_.name -eq $assetName })
if ($existing.Count -gt 0) {
    Write-Output "asset exists: size=$($existing[0].size) url=$($existing[0].browser_download_url)"
} else {
    Write-Output "uploading $([math]::Round((Get-Item $zipPath).Length/1MB,1)) MB ..."
    $up = curl.exe -sS -X POST -H "@$hdr" -H "Content-Type: application/zip" `
        --data-binary "@$zipPath" `
        "https://uploads.github.com/repos/$repo/releases/$($rel.id)/assets?name=$assetName"
    $a = $up | ConvertFrom-Json
    if ($a.state -eq 'uploaded') {
        Write-Output "uploaded: size=$($a.size) url=$($a.browser_download_url)"
    } else {
        Write-Output "upload response: $up"
    }
}
Remove-Item $hdr, $jsonPath -Force -ErrorAction SilentlyContinue
