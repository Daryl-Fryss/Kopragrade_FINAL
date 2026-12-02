# Query Design and Optimization

This document records the reporting queries, the indexes that support them, and a real
`EXPLAIN (ANALYZE, BUFFERS)` plan taken from the local `kopragrade_db`.

The demo queries live in `database/queries.sql`.

## 1. Reporting queries

| # | Query | Technique |
|---|---|---|
| 1 | One row per grading with farmer name, grade and confidence | `JOIN` across five tables |
| 2 | Farmers who have at least one approved buyer | `EXISTS` subquery |
| 3 | Monthly grade totals for one farmer | Common Table Expression (`WITH`) |
| 4 | Rank each farmer's samples by confidence | Window function `RANK() OVER (PARTITION BY ...)` |
| 5 | Pending/approved/rejected/revoked counters per farmer | `LEFT JOIN` + `count(*) FILTER (WHERE ...)` |
| 6 | The plan below | `EXPLAIN (ANALYZE, BUFFERS)` |

These are read-only examples for the IT 108 demonstration. The API's own history query is in
`backend/app/routers/history.py` and uses the same indexes.

## 2. Indexes created for the application

`database/schema.sql` creates:

```sql
CREATE INDEX idx_samples_user  ON kopragrade.copra_samples(user_id);
CREATE INDEX idx_images_sample ON kopragrade.copra_images(sample_id);
CREATE INDEX idx_results_image ON kopragrade.classification_results(image_id);
CREATE INDEX idx_results_class ON kopragrade.classification_results(quality_class_id);
CREATE INDEX idx_results_time  ON kopragrade.classification_results(classified_at DESC);
CREATE INDEX idx_access_farmer ON kopragrade.access_requests(farmer_id, status);
CREATE INDEX idx_access_buyer  ON kopragrade.access_requests(buyer_id, status);
CREATE INDEX ix_users_reset_token_hash ON kopragrade.users(reset_token_hash);
```

Each index matches a real access path:

- a farmer's history filters by `copra_samples.user_id` and sorts by `classified_at`;
- a result lookup joins `classification_results.image_id`;
- grade filters and dashboard counts use `quality_class_id`;
- access checks filter `access_requests` by farmer/buyer and status;
- password reset looks up the hashed token.

The composite access indexes put the equality column first (`farmer_id`, `buyer_id`) and the
status second, which is the order the privacy checks use.

## 3. Real plan

Query (same as item 6 in `database/queries.sql`, with a real farmer id):

```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT s.sample_code, q.class_name, r.confidence_score, r.classified_at
FROM kopragrade.classification_results AS r
JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id
WHERE s.user_id = 16
  AND q.class_name = 'Well-Dried'
ORDER BY r.classified_at DESC
LIMIT 20;
```

Measured output (PostgreSQL 18.6, local demo data: 132 results, 132 images, 131 samples):

```text
Limit  (cost=8.10..8.10 rows=1 width=147) (actual time=1.024..1.026 rows=8.00 loops=1)
  Buffers: shared hit=274
  ->  Sort  (cost=8.10..8.10 rows=1 width=147) (actual time=1.023..1.024 rows=8.00 loops=1)
        Sort Key: r.classified_at DESC
        Sort Method: quicksort  Memory: 25kB
        ->  Nested Loop  (actual time=0.181..0.468 rows=8.00 loops=1)
              ->  Nested Loop  (actual time=0.102..0.333 rows=66.00 loops=1)
                    ->  Nested Loop  (actual time=0.093..0.186 rows=66.00 loops=1)
                          ->  Seq Scan on classification_results r
                                (actual time=0.044..0.057 rows=132.00 loops=1)
                          ->  Memoize  (actual time=0.001..0.001 rows=0.50 loops=132)
                                ->  Index Scan using quality_classes_pkey on quality_classes q
                                      Filter: ((class_name)::text = 'Well-Dried'::text)
                    ->  Index Scan using copra_images_pkey on copra_images i
                          Index Cond: (image_id = r.image_id)
              ->  Index Scan using copra_samples_pkey on copra_samples s
                    Index Cond: (sample_id = i.sample_id)
                    Filter: (user_id = 16)
Planning Time: 3.583 ms
Execution Time: 1.096 ms
```

### Reading the plan

- **`Seq Scan` on `classification_results` is correct here.** The table has only 132 rows, so
  reading the whole table (1 buffer) is cheaper than an index lookup plus heap visits. PostgreSQL
  chooses the plan by cost, not by whether an index exists.
- **Primary-key index scans** are used for `copra_images`, `copra_samples` and
  `quality_classes` because those lookups return one row each.
- **`Memoize`** caches the three grade rows, avoiding repeated lookups for the same
  `quality_class_id`.
- **`Sort` + `Limit`** sorts the eight matching rows in 25 kB of memory; no disk sort is needed.
- **Total execution time is ~1.1 ms.** The query is fast because it is selective and the join
  columns are indexed.

The plan will change naturally as data grows. With thousands of results, PostgreSQL is expected to
use `idx_results_time` for the `ORDER BY ... LIMIT` and `idx_samples_user` to find one farmer's
samples first. No hint is required; the planner makes that choice from statistics.

## 4. How to keep the planner accurate

Run `ANALYZE` after large data changes:

```sql
ANALYZE kopragrade.classification_results;
ANALYZE kopragrade.copra_samples;
ANALYZE kopragrade.access_requests;
```

PostgreSQL's autovacuum daemon normally does this automatically. In pgAdmin, the maintenance
tool can run `VACUUM (ANALYZE)` on the whole database during a quiet period.

Check index usage:

```sql
SELECT relname AS table_name, indexrelname AS index_name, idx_scan, idx_tup_read
FROM pg_stat_user_indexes
WHERE schemaname = 'kopragrade'
ORDER BY idx_scan ASC, relname;
```

An index with `idx_scan = 0` after real use is a candidate for removal; an index with a very high
`idx_scan` is doing its job.

Check table size and bloat:

```sql
SELECT relname,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
       n_live_tup, n_dead_tup, last_autovacuum
FROM pg_stat_user_tables
WHERE schemaname = 'kopragrade'
ORDER BY pg_total_relation_size(relid) DESC;
```

## 5. Query-writing rules used in the project

1. **Filter before joining.** The API applies `user_id`, `status` and date filters in the query,
   not in Python after loading every row.
2. **Paginate at the database.** History uses `LIMIT`/`OFFSET` and returns `total` separately.
3. **Select only needed columns.** List responses do not load `copra_images.data`; the photo is
   fetched only by `/api/images/{filename}`.
4. **Avoid N+1 queries.** History joins the user and quality class in the same query instead of
   issuing one query per row.
5. **Reuse views for reports.** `v_grading_details` and `v_access_summary` keep reporting SQL in
   one place.
6. **Use `EXPLAIN (ANALYZE, BUFFERS)` before adding an index.** The plan above shows why a
   sequential scan can be the right choice for a small table.

## 6. Evidence for the defense

Run the plan yourself:

```
cd backend
.venv\Scripts\activate
psql "postgresql://postgres:PASSWORD@localhost:5432/kopragrade_db" -f ..\database\queries.sql
```

Or paste the `EXPLAIN` statement into pgAdmin's Query Tool and press **Explain Analyze**. The
important talking points are: the query uses nested loops with primary-key lookups, the small table
justifies a sequential scan, and the execution time is about 1 ms.
