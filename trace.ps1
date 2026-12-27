$ErrorActionPreference='Stop'
$env:CLASSPATH="target/test-classes;target/classes;$(Get-Content target/cp.txt -Raw)"
$catalog=Start-Process java -ArgumentList 'ru.study.catalog.Catalog --server.port=8092 --spring.application.name=catalog' -WindowStyle Hidden -PassThru -RedirectStandardOutput target/catalog.log
try {
    $app=Start-Process java -ArgumentList '-jar target/review-parser-1.0.0.jar --parser.demo-enabled=false --spring.datasource.url=jdbc:h2:mem:trace' -WindowStyle Hidden -PassThru -RedirectStandardOutput target/parser.log
    foreach($port in 8091,8092) {
        for($i=0;$i -lt 50;$i++) {
            Start-Sleep 1
            try {if((Invoke-RestMethod "http://127.0.0.1:$port/actuator/health").status -eq 'UP'){break}} catch {}
        }
        if($i -eq 50){throw "Timeout $port"}
    }
    $api='http://127.0.0.1:8091'
    $job=Invoke-RestMethod "$api/parse" -Method Post -ContentType application/json -Body '{"urls":["http://127.0.0.1:8092/demo/product/1","http://127.0.0.1:8092/demo/product/99"]}'
    Start-Sleep 9
    Invoke-RestMethod "$api/jobs/$($job.id)" | ConvertTo-Json | Set-Content target/job.json
    (Invoke-RestMethod "$api/actuator/prometheus" -Headers @{Accept='text/plain'}) -split "`n" | Where-Object {$_ -match '^parser_(pages|saved)'} | Set-Content target/counters.txt
    $data=(Invoke-RestMethod 'http://127.0.0.1:16686/api/traces?service=review-parser&operation=parser.page&limit=5').data
    $trace=$data | Where-Object {$_.processes.PSObject.Properties.Value.serviceName -contains 'catalog'} | Select-Object -First 1
    if(!$trace){throw 'Trace missing'}
    $trace.spans | Sort-Object startTime | Select-Object traceID,spanID,operationName,references,startTime,duration,@{Name='service';Expression={$trace.processes.($_.processID).serviceName}} | ConvertTo-Json -Depth 10 | Set-Content target/distributed.json
} finally {
    if($app -and !$app.HasExited){Stop-Process -Id $app.Id}
    if(!$catalog.HasExited){Stop-Process -Id $catalog.Id}
}
