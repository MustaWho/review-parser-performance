package ru.study.reviews.service;

import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.tracing.Tracer;
import java.util.function.Supplier;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

@Component
public record Stages(Tracer tracer, MeterRegistry meters) {
    public <T> T measure(String name, Supplier<T> action) {
        var span = tracer.nextSpan().name("parser." + name).start();
        long start = System.nanoTime();
        try (var scope = tracer.withSpan(span)) {
            try {
                return action.get();
            } catch (RuntimeException ex) {
                span.error(ex);
                throw ex;
            } finally {
                long ns = System.nanoTime() - start;
                meters.timer("parser." + name).record(ns, java.util.concurrent.TimeUnit.NANOSECONDS);
                LoggerFactory.getLogger(Stages.class).info("stage={} us={}", name, ns / 1000);
            }
        } finally {
            span.end();
        }
    }
}
