$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
& ./scripts/Build-F15HudPlus.ps1 -FSeries6WBTrial
& ./scripts/Build-F15-6WBProbe.ps1
$name='HUD-Plus-F34-6WB-v1.1.0-f34.1-Standalone'
$d=(New-Item -ItemType Directory -Force "out/$([guid]::NewGuid())/$name").FullName
Copy-Item out/HUD-Plus-F34-6WB-Diagnostic "$d/Diagnostic" -Recurse
Copy-Item scripts/Run-F-Series-6WBTrial.*,scripts/HUD-Plus-F34.cmd,docs/README.txt $d
Copy-Item out/f-series-6wb-trial-worker/hudplus-worker.so "$d/hudplus-6wb-trial.so"
Compress-Archive -Path plugin/images/55001.png,plugin/images/55002.png -DestinationPath "$d/../images.zip"
$files=[ordered]@{'libHUDPlusF34.so'='out/f-series-6wb-trial-worker/libHUDPlusF34.so';'template'='plugin/HUDPlusF34.manifest';'HUDPlusF34.xml'='plugin/HUDPlusF34.xml';'HUDPlusF34_ALL_Images.zip'="$d/../images.zip"}
$buf=[IO.MemoryStream]::new()
$lines=foreach($key in $files.Keys){
    $bytes=[IO.File]::ReadAllBytes((Resolve-Path $files[$key]).Path)
    'dd if="$W/input" of="$S/{0}" bs=1 skip={1} count={2} 2>/dev/null' -f $key,$buf.Length,$bytes.Length
    'test "$(wc -c < "$S/{0}")" -eq {1}' -f $key,$bytes.Length
    $buf.Write($bytes,0,$bytes.Length)
}
[IO.File]::WriteAllBytes("$d/F34.bin",$buf.ToArray())
(Get-Content scripts/F34.ksh -Raw).Replace('TOTAL_BYTES',[string]$buf.Length).Replace('EXTRACT_FILES',($lines -join [char]10)) | Set-Content "$d/F34.ksh" -Encoding ascii
(Get-Content scripts/F34.ps1 -Raw).Replace('PLUGIN_HASH',(Get-FileHash "$d/F34.bin").Hash) | Set-Content "$d/F34.ps1" -Encoding ascii
Compress-Archive -LiteralPath $d -DestinationPath "../$name.zip" -Force
Get-FileHash "../$name.zip"
$d
