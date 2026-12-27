param([string]$JMeter='.tools/apache-jmeter-5.6.3/bin/ApacheJMeter.jar',[string]$Out='target/run')
$ErrorActionPreference='Stop'
New-Item $Out -ItemType Directory -Force | Out-Null
$api='http://127.0.0.1:8091'
function Invoke-LoadTest($label,$duration) {
    java -Xmx512m -jar $JMeter -n -t load.jmx "-Jseconds=$duration" -l "$Out/$label.jtl" -j "$Out/$label-jmeter.log"
    if ($LASTEXITCODE) {throw 'JMeter failed'}
}
foreach($v in 'before','after') {
    $app=Start-Process java -ArgumentList "-Xms384m -Xmx384m -XX:ActiveProcessorCount=4 -XX:+UseG1GC -Xlog:gc:file=$Out/$v.gc:time -jar target/review-parser-1.0.0.jar --spring.profiles.active=load --parser.variant=$v --management.tracing.sampling.probability=0.01" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/$v.log" -RedirectStandardError "$Out/$v.err"
    try {
        for ($i=0;$i -lt 60;$i++) {
            Start-Sleep 1
            if ($app.HasExited) {throw "Application failed, see $Out/$v.log"}
            try {if ((Invoke-RestMethod "$api/actuator/health").status -eq 'UP'){break}} catch {}
        }
        if ($i -eq 60) {throw 'Timeout'}
        Invoke-LoadTest "warm-$v" 6
        jcmd $app.Id JFR.start settings=profile name=test
        $start=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        Invoke-LoadTest $v 25
        jcmd $app.Id JFR.stop name=test "filename=$Out/$v.jfr"
        foreach($key in 'info','health','metrics','metrics/http.server.requests','threaddump','prometheus'){
            Invoke-WebRequest "$api/actuator/$key" -OutFile "$Out/$v-$($key.Replace('/','-')).txt"
        }
        jcmd $app.Id GC.class_histogram | Set-Content "$Out/$v-heap.txt"
        jcmd $app.Id GC.heap_dump "$Out/$v.hprof"
    } finally { if (!$app.HasExited) {Stop-Process -Id $app.Id} }
}

