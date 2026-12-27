package ru.study.reviews.repository;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.OffsetDateTime;
import java.util.HexFormat;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import ru.study.reviews.model.Review;

@Repository
public class ReviewRepository {
    private final JdbcTemplate jdbc;
    public ReviewRepository(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @org.springframework.beans.factory.annotation.Value("${parser.variant}")
    private String variant;

    @jakarta.annotation.PostConstruct
    void init() {
        jdbc.execute("SET MODE MySQL");
        if ("after".equals(variant)) {
            jdbc.execute("CREATE INDEX IF NOT EXISTS idx_review_date ON reviews(review_date DESC, id ASC)");
            jdbc.execute("CREATE INDEX IF NOT EXISTS idx_review_rating ON reviews(rating DESC, id ASC)");
        }
    }

    @org.springframework.transaction.annotation.Transactional
    public int saveAll(List<Review> reviews) {
        if ("before".equals(variant)) return original(reviews);
        var rows = reviews.stream().map(r -> new Object[]{fingerprint(r), r.sourceUrl(), r.author(),
                r.text(), r.rating(), r.date(), r.collectedAt()})
                .sorted(java.util.Comparator.comparing(row -> (String) row[0])).toList();
        return java.util.Arrays.stream(jdbc.batchUpdate("""
                INSERT IGNORE INTO reviews(fingerprint,source_url,author,review_text,rating,review_date,collected_at)
                VALUES (?,?,?,?,?,?,?)
                """, rows)).sum();
    }

    private synchronized int original(List<Review> reviews) {
        int added = 0;
        for (Review r : reviews) {
            String key = fingerprint(r);
            added += jdbc.update("""
                INSERT INTO reviews (fingerprint, source_url, author, review_text, rating, review_date, collected_at)
                SELECT ?, ?, ?, ?, ?, ?, ? WHERE NOT EXISTS
                (SELECT 1 FROM reviews WHERE fingerprint = ?)
                """, key, r.sourceUrl(), r.author(), r.text(), r.rating(), r.date(), r.collectedAt(), key);
        }
        return added;
    }

    public ru.study.reviews.service.AnswerService.Answer page(String sort, String direction,
            Double min, String author, String url, int page, int size) {
        String column = switch (sort) {
            case "rating" -> "rating";
            case "date" -> "review_date";
            case "author" -> "LOWER(author)";
            case "id" -> "id";
            default -> throw new IllegalArgumentException("sort");
        };
        String where = " FROM reviews WHERE 1=1";
        var args = new java.util.ArrayList<Object>();
        if (min != null) { where += " AND rating >= ?"; args.add(min); }
        if (author != null) { where += " AND LOCATE(LOWER(?), LOWER(author)) > 0"; args.add(author); }
        if (url != null) { where += " AND source_url = ?"; args.add(url); }
        long count = jdbc.queryForObject("SELECT COUNT(*)" + where, Long.class, args.toArray());
        String order = column + ("desc".equalsIgnoreCase(direction) ? " DESC" : " ASC")
                + ("id".equals(column) ? "" : ", id ASC");
        args.add(size);
        args.add((long) page * size);
        var rows = jdbc.query("SELECT *" + where + " ORDER BY " + order + " LIMIT ? OFFSET ?", ROW, args.toArray());
        return new ru.study.reviews.service.AnswerService.Answer(rows, count, page, size);
    }

    public List<Review> findAll() {
        return jdbc.query("SELECT * FROM reviews", ROW);
    }

    private static final org.springframework.jdbc.core.RowMapper<Review> ROW = (rs, n) -> new Review(
                rs.getLong("id"), rs.getString("source_url"), rs.getString("author"),
                rs.getString("review_text"), rs.getDouble("rating"),
                rs.getDate("review_date").toLocalDate(),
                rs.getObject("collected_at", OffsetDateTime.class));

    private String fingerprint(Review r) {
        try {
            // Length-delimited fields avoid ambiguous concatenations.
            StringBuilder value = new StringBuilder();
            for (String field : List.of(r.sourceUrl(), r.author(), r.text(),
                    Double.toString(r.rating()), r.date().toString())) {
                value.append(field.length()).append(':').append(field);
            }
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(value.toString().getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
    }
}
