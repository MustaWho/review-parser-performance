package ru.study.reviews.service;

import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.tracing.Tracer;
import java.util.function.Supplier;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

@Component
public record Stages(Tracer tracer, MeterRegistry meters, io.opentelemetry.sdk.logs.SdkLoggerProvider logs) {
    public <T> T measure(String name, Supplier<T> action) {
        var span = tracer.nextSpan().name("parser." + name).start();
        long start = System.nanoTime();
        try (var scope = tracer.withSpan(span)) {
            boolean success = false;
            try {
                T result = action.get();
                success = true;
                return result;
            } catch (RuntimeException ex) {
                span.error(ex);
                throw ex;
            } finally {
                long ns = System.nanoTime() - start;
                meters.timer("parser." + name).record(ns, java.util.concurrent.TimeUnit.NANOSECONDS);
                if (io.opentelemetry.api.trace.Span.current().getSpanContext().isSampled()) {
                    logs.get("parser.stages").logRecordBuilder()
                            .setTimestamp(java.time.Instant.now())
                            .setContext(io.opentelemetry.context.Context.current())
                            .setSeverity(success ? io.opentelemetry.api.logs.Severity.INFO
                                    : io.opentelemetry.api.logs.Severity.ERROR)
                            .setBody("parser." + name)
                            .setAttribute(io.opentelemetry.api.common.AttributeKey.longKey("duration.us"), ns / 1000)
                            .emit();
                }
                LoggerFactory.getLogger(Stages.class).info("stage={} us={}", name, ns / 1000);
            }
        } finally {
            span.end();
        }
    }
}
