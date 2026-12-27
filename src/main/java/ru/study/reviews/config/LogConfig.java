package ru.study.reviews.config;

import io.opentelemetry.api.common.Attributes;
import io.opentelemetry.exporter.otlp.http.logs.OtlpHttpLogRecordExporter;
import io.opentelemetry.sdk.logs.SdkLoggerProvider;
import io.opentelemetry.sdk.logs.export.BatchLogRecordProcessor;
import io.opentelemetry.sdk.resources.Resource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
class LogConfig {
    @Bean(destroyMethod = "close")
    SdkLoggerProvider stageLogs(@Value("${parser.logs.endpoint:}") String endpoint,
                                @Value("${spring.application.name}") String service) {
        var builder = SdkLoggerProvider.builder().setResource(Resource.getDefault().merge(
                Resource.create(Attributes.builder().put("service.name", service).build())));
        if (!endpoint.isBlank()) {
            var exporter = OtlpHttpLogRecordExporter.builder().setEndpoint(endpoint).build();
            builder.addLogRecordProcessor(BatchLogRecordProcessor.builder(exporter).build());
        }
        return builder.build();
    }
}
