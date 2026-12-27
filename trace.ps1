$ErrorActionPreference='Stop'
$catalog=Start-Process java -ArgumentList '-jar target/review-parser-1.0.0-catalog.jar' -WindowStyle Hidden -PassThru -RedirectStandardOutput target/catalog.log
try {
    $app=Start-Process java -ArgumentList '-jar target/review-parser-1.0.0.jar --parser.demo-enabled=false --parser.local-catalog=false --parser.logs.endpoint=http://127.0.0.1:14318/v1/logs --spring.datasource.url=jdbc:h2:mem:trace' -WindowStyle Hidden -PassThru -RedirectStandardOutput target/parser.log
    foreach($port in 8091,8092) {
        for($i=0;$i -lt 50;$i++) {
            Start-Sleep 1
            try {if((Invoke-RestMethod "http://127.0.0.1:$port/actuator/health").status -eq 'UP'){break}} catch {}
        }
        if($i -eq 50){throw "Timeout $port"}
    }
    $api='http://127.0.0.1:8091'
    $traceId=[Guid]::NewGuid().ToString('N')
    $job=Invoke-RestMethod "$api/parse" -Headers @{traceparent="00-$traceId-0123456789abcdef-01"} -Method Post -ContentType application/json -Body '{"urls":["http://127.0.0.1:8092/demo/product/1","http://127.0.0.1:8092/demo/product/99"]}'
    Start-Sleep 10
    Invoke-RestMethod "$api/jobs/$($job.id)" | ConvertTo-Json | Set-Content target/job.json
    (Invoke-RestMethod "$api/actuator/prometheus" -Headers @{Accept='text/plain'}) -split "`n" | Where-Object {$_ -match '^parser_(pages|saved)'} | Set-Content target/counters.txt
    $data=(Invoke-RestMethod "http://127.0.0.1:16686/api/traces/$traceId").data
    $trace=$data | Where-Object {$_.processes.PSObject.Properties.Value.serviceName -contains 'catalog'} | Select-Object -First 1
    if(!$trace){throw 'Trace missing'}
    $trace.spans | Sort-Object startTime | Select-Object traceID,spanID,operationName,references,startTime,duration,@{Name='service';Expression={$trace.processes.($_.processID).serviceName}} | ConvertTo-Json -Depth 10 | Set-Content target/distributed.json
    $events = docker compose logs --no-log-prefix collector 2>&1 | Out-String
    $records = $events -split 'LogRecord #\d+' | Where-Object {$_ -match "Trace ID: $traceId"}
    if($records.Count -ne 6){throw "Expected 6 OTLP logs, got $($records.Count)"}
    $records | ForEach-Object {
        $entry=$_
        $spanId=[regex]::Match($entry,'Span ID: ([0-9a-f]+)').Groups[1].Value
        $name=[regex]::Match($entry,'Body: Str\((parser\.\w+)\)').Groups[1].Value
        $span=$trace.spans | Where-Object {$_.spanID -eq $spanId -and $_.operationName -eq $name}
        if(!$span -or $entry.Contains('Timestamp: 1970')){throw "Invalid event $spanId"}
        [pscustomobject]@{
            traceId=$traceId
            spanId=$spanId
            stage=$name
            time=[regex]::Match($entry,'(?m)^Timestamp: (.+)').Groups[1].Value.Trim()
            severity=[regex]::Match($entry,'SeverityNumber: (\w+)').Groups[1].Value
            logUs=[int][regex]::Match($entry,'duration.us: Int\((\d+)').Groups[1].Value
            spanUs=$span.duration
        }
    } | ConvertTo-Json | Set-Content target/collector.json
} finally {
    if($app -and !$app.HasExited){Stop-Process -Id $app.Id}
    if(!$catalog.HasExited){Stop-Process -Id $catalog.Id}
}
