param([string]$JMeter='.tools/apache-jmeter-5.6.3/bin/ApacheJMeter.jar',[string]$Out='measurements/run',
      [ValidateSet('before','after')][string[]]$Variants=@('before','after'),
      [switch]$AsyncLog)
$ErrorActionPreference='Stop'
if(Test-Path "$Out/*.jtl"){throw "Use an empty output folder: $Out"}
New-Item $Out -ItemType Directory -Force | Out-Null
$api='http://127.0.0.1:8091'
function Invoke-LoadTest($label,$duration) {
    $client=Start-Process java -WindowStyle Hidden -PassThru -ArgumentList "-Xmx512m -jar `"$JMeter`" -n -t load.jmx -Jseconds=$duration -l $Out/$label.jtl -j $Out/$label-jmeter.log" -RedirectStandardOutput "$Out/$label-client.log"
    try {
        if ($duration -gt 10) {
            for ($n=1;$n -le 3;$n++) {
                Start-Sleep 5
                $threads=(Invoke-RestMethod "$api/actuator/threaddump").threads
                $threads | Where-Object {$_.threadName -match 'review-worker|http-nio.*exec|ForkJoinPool'} |
                    ForEach-Object {
                        [pscustomobject]@{
                            name=$_.threadName
                            state=$_.threadState
                            owner=$_.lockOwnerId
                            stack=@($_.stackTrace | Where-Object {$_.className -match 'ru.study|org.h2|java.util.concurrent|java.util.stream|java.util.TimSort'} | ForEach-Object {"$($_.className).$($_.methodName)"})
                        }
                    } | ConvertTo-Json -Depth 6 | Set-Content "$Out/$label-live-$n.json"
            }
        }
        $client.WaitForExit()
        if ($client.ExitCode) {throw 'JMeter failed'}
    } finally {if(!$client.HasExited){Stop-Process -Id $client.Id}}
}
$profiles=if($AsyncLog){'load'}else{'load,sync'}
foreach($v in $Variants) {
    $app=Start-Process java -ArgumentList "-Xms384m -Xmx384m -XX:ActiveProcessorCount=4 -XX:+UseG1GC -Xlog:gc:file=$Out/$v.gc:time -jar target/review-parser-1.0.0.jar --spring.profiles.active=$profiles --parser.variant=$v --management.tracing.sampling.probability=0.01" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/$v.log" -RedirectStandardError "$Out/$v.err"
    try {
        for ($i=0;$i -lt 60;$i++) {
            Start-Sleep 1
            if ($app.HasExited) {throw "Application failed, see $Out/$v.log"}
            try {if ((Invoke-RestMethod "$api/actuator/health").status -eq 'UP'){break}} catch {}
        }
        if ($i -eq 60) {throw 'Timeout'}
        Invoke-LoadTest "warm-$v" 6
        jcmd $app.Id JFR.start settings=profile name=test
        $metric="$api/actuator/metrics/http.server.requests?tag=uri%3A%2Fanswer"
        Invoke-WebRequest $metric -OutFile "$Out/$v-start.json"
        Invoke-LoadTest $v 25
        Invoke-WebRequest $metric -OutFile "$Out/$v-end.json"
        jcmd $app.Id JFR.stop name=test "filename=$Out/$v.jfr"
        foreach($key in 'info','health','metrics','metrics/http.server.requests','threaddump','prometheus'){
            Invoke-WebRequest "$api/actuator/$key" -OutFile "$Out/$v-$($key.Replace('/','-')).txt"
        }
        jcmd $app.Id GC.class_histogram | Set-Content "$Out/$v-heap.txt"
        jcmd $app.Id GC.heap_dump "$Out/$v.hprof"
    } finally { if (!$app.HasExited) {Stop-Process -Id $app.Id} }
}
