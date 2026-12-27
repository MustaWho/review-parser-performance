package ru.study.reviews.config;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;
import ru.study.catalog.DemoController;

@Configuration
@ConditionalOnProperty(name="parser.local-catalog", havingValue="true", matchIfMissing=true)
@Import(DemoController.class)
class LocalCatalog { }
