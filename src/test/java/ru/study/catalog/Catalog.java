package ru.study.catalog;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.jdbc.DataSourceAutoConfiguration;
import org.springframework.context.annotation.Import;
import ru.study.reviews.controller.DemoController;

// Standalone fixture service for the distributed tracing experiment.
@SpringBootApplication(exclude = DataSourceAutoConfiguration.class)
@Import(DemoController.class)
public class Catalog {
    public static void main(String[] args) {
        SpringApplication.run(Catalog.class, args);
    }
}
