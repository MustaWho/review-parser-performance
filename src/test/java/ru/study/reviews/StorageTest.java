package ru.study.reviews;

import java.time.*;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import ru.study.reviews.repository.ReviewRepository;
import ru.study.reviews.model.Review;
import static org.assertj.core.api.Assertions.*;

@SpringBootTest(properties={"spring.datasource.url=jdbc:h2:mem:storage","parser.demo-enabled=false"})
class StorageTest {
    @Autowired JdbcTemplate db;
    @Autowired ReviewRepository repository;

    @Test void failingBatchRollsBackEveryRow() {
        var now = OffsetDateTime.now();
        var valid = new Review(null, "url", "Test", "ok", 4, LocalDate.now(), now);
        var invalid = new Review(null, "url", "a".repeat(501), "invalid", 4, LocalDate.now(), now);
        assertThatThrownBy(() -> repository.saveAll(List.of(valid, invalid)))
                .isInstanceOf(org.springframework.dao.DataAccessException.class);
        assertThat(db.queryForObject("SELECT COUNT(*) FROM reviews", Long.class)).isZero();
        assertThat(repository.saveAll(List.of(valid,valid))).isOne();
        assertThat(repository.saveAll(List.of(valid))).isZero();
    }

    @Test void bothOrderingsUseIndexes() {
        for (String column : List.of("review_date","rating")) {
            String plan = db.queryForObject("EXPLAIN SELECT * FROM reviews ORDER BY "
                    + column + " DESC, id ASC LIMIT 20", String.class);
            assertThat(plan).containsIgnoringCase(column.equals("rating") ? "idx_review_rating" : "idx_review_date")
                    .containsIgnoringCase("index sorted");
        }
    }
}
