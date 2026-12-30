$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
& ./scripts/Build-F15HudPlus.ps1 -FSeries6WBTrial
& ./scripts/Build-F15-6WBProbe.ps1
$name='HUD-Plus-F30-F15-F34-6WB-v1.1.0-6wb.5-Standalone'
$d=(New-Item -ItemType Directory -Force "out/$([guid]::NewGuid())/$name").FullName
Copy-Item out/HUD-Plus-6WB-Auto-Diagnostic "$d/Diagnostic" -Recurse
Copy-Item scripts/Run-F-Series-6WBTrial.*,scripts/HUD-Plus-6WB.cmd,docs/README.txt $d
Copy-Item out/f-series-6wb-trial-worker/hudplus-worker.so "$d/hudplus-6wb-trial.so"
Compress-Archive -Path plugin/images/55001.png,plugin/images/55002.png -DestinationPath "$d/../images.zip"
$files=[ordered]@{'libHUDPlus6WB.so'='out/f-series-6wb-trial-worker/libHUDPlus6WB.so';'template'='plugin/HUDPlus6WB.manifest';'HUDPlus6WB.xml'='plugin/HUDPlus6WB.xml';'HUDPlus6WB_ALL_Images.zip'="$d/../images.zip"}
$buf=[IO.MemoryStream]::new()
$lines=foreach($key in $files.Keys){
    $bytes=[IO.File]::ReadAllBytes((Resolve-Path $files[$key]).Path)
    'dd if="$W/input" of="$S/{0}" bs=1 skip={1} count={2} 2>/dev/null' -f $key,$buf.Length,$bytes.Length
    'test "$(wc -c < "$S/{0}")" -eq {1}' -f $key,$bytes.Length
    $buf.Write($bytes,0,$bytes.Length)
}
[IO.File]::WriteAllBytes("$d/6WB.bin",$buf.ToArray())
(Get-Content scripts/6WB.ksh -Raw).Replace('TOTAL_BYTES',[string]$buf.Length).Replace('EXTRACT_FILES',($lines -join [char]10)) | Set-Content "$d/6WB.ksh" -Encoding ascii
(Get-Content scripts/6WB.ps1 -Raw).Replace('PLUGIN_HASH',(Get-FileHash "$d/6WB.bin").Hash) | Set-Content "$d/6WB.ps1" -Encoding ascii
Compress-Archive -LiteralPath $d -DestinationPath "../$name.zip" -Force
Get-FileHash "../$name.zip"
$d
