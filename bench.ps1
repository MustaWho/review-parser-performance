$ErrorActionPreference='Stop'
New-Item results -ItemType Directory -Force | Out-Null
$env:CLASSPATH="target/test-classes;target/classes;$(Get-Content target/cp.txt -Raw)"
java -Xms384m -Xmx384m -XX:ActiveProcessorCount=4 org.openjdk.jmh.Main ParserBench -prof gc -rf json -rff results/jmh.json
if ($LASTEXITCODE) {throw 'JMH failed'}
