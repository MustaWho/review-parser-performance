param([int]$Threads=1,[string]$Output='results/jmh.json')
$ErrorActionPreference='Stop'
New-Item results -ItemType Directory -Force | Out-Null
$env:CLASSPATH="target/test-classes;target/classes;$(Get-Content target/cp.txt -Raw)"
java -Xms384m -Xmx384m -XX:ActiveProcessorCount=4 org.openjdk.jmh.Main ParserBench -t $Threads -prof gc -rf json -rff $Output
if ($LASTEXITCODE) {throw 'JMH failed'}
$report=Get-Content $Output -Raw | ConvertFrom-Json
if($report.Count -ne 3){throw 'Incomplete benchmark'}
foreach($method in $report){$method.jvm='java'}
$report | ConvertTo-Json -Depth 30 | Set-Content $Output
