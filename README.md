# Производительность парсера отзывов

Итоговая работа по дисциплине «Управление производительностью приложений». Вариант 5. Преподаватель Василий Москалев.

[Презентация PowerPoint](results/Performance.pptx) · [Отчёт](REPORT.md) · [Таблица JMeter](results/jmeter.csv) · [Grafana](results/dashboard.png) · [Jaeger](results/jaeger.png) · [Результаты JMH](results/jmh.json)

**[Проверка по четырём критериям и контрольные измерения](CHECK.md)**

Проект продолжает [работу по многопоточности](https://github.com/MustaWho/TiPMnogopotok-final). Приложение извлекает из HTML отзывы Schema.org в разметке JSON-LD, сохраняет их в H2 и отдаёт страницы с фильтрами и сортировкой.

**Первый локальный опыт.** На базе из 10 000 строк при восьми читателях и двух отправителях заданий пропускная способность GET /answer выросла с 420 до 9 264 запросов/с. 95-й процентиль времени ответа снизился с 34 до 2 мс. Повторная проверка с асинхронным журналом дала рост с 716 до 12 410 запросов/с при p95 от 19 до 1 мс. Оба опыта измеряют первую страницу на H2 в памяти. [Три опыта и разбор различий](CHECK.md). Для проверки опубликованных данных без запуска стенда выполните `python verify.py`.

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

Открыть [Actuator](http://127.0.0.1:8091/actuator), [Prometheus Targets](http://127.0.0.1:19090/targets), [Grafana](http://127.0.0.1:13000/d/reviews/parser-otzyvov) и [этапы парсинга](http://127.0.0.1:13000/d/parser-details/), [Jaeger](http://127.0.0.1:16686). Два JAR из одной сборки запускаются отдельно. Для распределённого опыта используйте trace.ps1. Интерфейсы предназначены для локальной работы. Парсер принимает произвольные HTTP(S) URL. Использовать только доверенные адреса и не выставлять сервис в интернет.

## Воспроизведение измерений

Остановить обычный запуск через Ctrl+C. Оставить Docker Compose включённым. Указать путь к распакованному Apache JMeter 5.6.3. Каждый сценарий запускать отдельно, чтобы они не делили процессор.

```powershell
.\load.ps1 -JMeter 'C:\tools\apache-jmeter-5.6.3\bin\ApacheJMeter.jar' -Out measurements/run
python analysis.py measurements/run measurements/report
.\bench.ps1 -Output measurements/report/jmh.json
.\bench.ps1 -Threads 4 -Output measurements/report/jmh-4.json
.\trace.ps1
docker compose down
```

Для повторного замера выбрать новую папку вместо measurements/run в обеих командах. Скрипт защищает существующие JTL от повторной записи. Параметр `-AsyncLog` включает асинхронную запись логов при тестировании. Без него load.ps1 использует профиль sync для сравнения с первым опытом. Анализ использует Python 3.11+ без внешних библиотек и сохраняет новые результаты в measurements/report. Для трассировки скрипт запускает каталог на 8092 и парсер на 8091, сохраняет job.json, counters.txt, collector.json и distributed.json в target. До остановки стенда команда `docker compose logs collector` показывает экспортированные события с идентификаторами трасс. Инструкции по VisualVM и интерпретация данных приведены в [отчёте](REPORT.md).

[Исходный JTL до изменений](results/before.jtl.gz) и [после](results/after.jtl.gz) сжаты gzip. Их можно распаковать и открыть в JMeter через Aggregate Report. Полные снимки памяти, профили JVM и журналы остаются локально в measurements/run.
