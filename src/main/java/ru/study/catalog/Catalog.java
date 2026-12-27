package ru.study.catalog;

import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.jdbc.DataSourceAutoConfiguration;

@SpringBootApplication(exclude = DataSourceAutoConfiguration.class)
public class Catalog {
    public static void main(String[] args) {
        new org.springframework.boot.builder.SpringApplicationBuilder(Catalog.class)
                .profiles("catalog").run(args);
    }
}
