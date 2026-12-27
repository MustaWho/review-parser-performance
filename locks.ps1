param([string]$Run="measurements/run",[string]$Output="measurements/report")
$ErrorActionPreference='Stop'
New-Item $Output -ItemType Directory -Force | Out-Null
foreach($variant in 'before','after'){
    $dump = jfr print --events jdk.ThreadPark --stack-depth 32 "$Run/$variant.jfr" | Out-String
    if($LASTEXITCODE){throw 'JFR failed'}
    $waits=@($dump -split 'jdk.ThreadPark \{' | Where-Object {$_ -match 'Stages\.measure' -and $_ -match 'OutputStreamAppender\.writeBytes'})
    "$variant : $($waits.Count) ThreadPark events in Stages.measure / OutputStreamAppender.writeBytes"
    $waits | ForEach-Object {
        ($_ -split '\r?\n' | Where-Object {$_ -match 'startTime =|duration =|eventThread =' } | ForEach-Object {$_.Trim()}) -join ' '
    } | Set-Content "$Output/$variant-waits.txt"
    if(!$waits.Count){'No matching ThreadPark events' | Set-Content "$Output/$variant-waits.txt"}
}
