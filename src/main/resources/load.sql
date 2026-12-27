INSERT INTO reviews (fingerprint,source_url,author,review_text,rating,review_date,collected_at)
SELECT 'seed-' || X, 'demo', 'Author ' || MOD(X,100), REPEAT('review ',30),
1+MOD(X,5), DATEADD('DAY',MOD(X,365),DATE '2025-01-01'), CURRENT_TIMESTAMP FROM SYSTEM_RANGE(1,10000);
