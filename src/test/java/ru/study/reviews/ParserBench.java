package ru.study.reviews;

import java.util.*;
import java.util.concurrent.TimeUnit;
import org.openjdk.jmh.annotations.*;
import ru.study.reviews.service.ReviewHtmlParser;
import com.fasterxml.jackson.databind.ObjectMapper;

@State(Scope.Benchmark)
@BenchmarkMode(Mode.AverageTime)
@OutputTimeUnit(TimeUnit.MILLISECONDS)
@Warmup(iterations=3, time=1)
@Measurement(iterations=5, time=1)
@Fork(2)
public class ParserBench {
    private final ReviewHtmlParser parser = new ReviewHtmlParser(new ObjectMapper());
    private List<String> pages;

    @Setup public void setup() throws Exception {
        try (var in = getClass().getResourceAsStream("/demo/product-1.html")) {
            pages = Collections.nCopies(64, new String(in.readAllBytes(), java.nio.charset.StandardCharsets.UTF_8));
        }
        if (loop()!=192 || stream()!=192 || parallel()!=192) throw new IllegalStateException();
    }

    private int parse(String html) { return parser.parse("demo", html).size(); }

    @Benchmark public int loop() {
        int count = 0;
        for (String page : pages) count += parse(page);
        return count;
    }

    @Benchmark public int stream() { return pages.stream().mapToInt(this::parse).sum(); }
    @Benchmark public int parallel() { return pages.parallelStream().mapToInt(this::parse).sum(); }
}
