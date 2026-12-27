# Производительность парсера отзывов

Итоговая работа по дисциплине «Управление производительностью приложений». Вариант 5. Преподаватель Василий Москалев.

[Презентация PowerPoint](results/Performance.pptx) · [Отчёт](REPORT.md) · [Таблица JMeter](results/jmeter.csv) · [Grafana](results/dashboard.png) · [Jaeger](results/jaeger.png) · [Результаты JMH](results/jmh.json)

Проект продолжает [работу по многопоточности](https://github.com/MustaWho/TiPMnogopotok-final). Приложение извлекает из HTML отзывы Schema.org в разметке JSON-LD, сохраняет их в H2 и отдаёт страницы с фильтрами и сортировкой.

**Результат локального опыта.** На базе из 10 000 строк при восьми читателях и двух отправителях заданий пропускная способность GET /answer выросла с 420 до 9 264 запросов/с. 95-й процентиль времени ответа снизился с 34 до 2 мс. Это измерение первой страницы на H2 в памяти.

![Шесть графиков Grafana для двух последовательных запусков](results/dashboard.png)

## Запуск

Нужны JDK 21 с JAVA_HOME и java, javac, jcmd, jfr в PATH. Команды рассчитаны на PowerShell 7 и Docker Desktop с Linux-контейнерами. Для первого запуска нужен интернет. Выполнять из корня проекта.

```powershell
docker compose up -d
.\mvnw.cmd package dependency:build-classpath "-Dmdep.outputFile=target/cp.txt"
java -jar target/review-parser-1.0.0.jar
```

Открыть [список отзывов](http://127.0.0.1:8091/answer). При старте и раз в минуту планировщик загружает две локальные страницы. После первой обработки в базе будет пять отзывов. Данные сохраняются в data. В другом терминале можно создать задание вручную.

```powershell
$api='http://127.0.0.1:8091'
$j=Invoke-RestMethod "$api/parse" -Method Post -ContentType application/json -Body '{"urls":["http://127.0.0.1:8091/demo/product/1"]}'
Invoke-RestMethod "$api/jobs/$($j.id)"
Invoke-RestMethod "$api/answer?minRating=4&sort=rating&size=2"
```

Открыть [Actuator](http://127.0.0.1:8091/actuator), [Prometheus Targets](http://127.0.0.1:19090/targets), [Grafana](http://127.0.0.1:13000/d/reviews/parser-otzyvov) и [Jaeger](http://127.0.0.1:16686). Интерфейсы предназначены для локальной работы. Парсер принимает произвольные HTTP(S) URL. Использовать только доверенные адреса и не выставлять сервис в интернет.

## Воспроизведение измерений

Остановить обычный запуск через Ctrl+C. Оставить Docker Compose включённым. Указать путь к распакованному Apache JMeter 5.6.3. Каждый сценарий запускать отдельно, чтобы они не делили процессор.

```powershell
.\load.ps1 -JMeter 'C:\tools\apache-jmeter-5.6.3\bin\ApacheJMeter.jar' -Out target/run
python analysis.py target/run
.\bench.ps1
.\trace.ps1
docker compose down
```

Для повторного замера выбрать новую папку вместо target/run в обеих командах. JMeter дописывает существующие JTL. Анализ использует Python 3.11+ без внешних библиотек и обновляет файлы в results. JMH перезаписывает results/jmh.json. Для трассировки скрипт запускает каталог на 8092 и парсер на 8091, сохраняет job.json, counters.txt и distributed.json в target. Инструкции по VisualVM и интерпретация данных приведены в [отчёте](REPORT.md).

[Исходный JTL до изменений](results/before.jtl.gz) и [после](results/after.jtl.gz) сжаты gzip. Их можно распаковать и открыть в JMeter через Aggregate Report. Полные снимки памяти, профили JVM и журналы остаются локально в target/run.
