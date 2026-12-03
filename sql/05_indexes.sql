-- =====================================================================
-- 05_indexes.sql - Sathwika Roy Tulasi
-- Step 5 of 6: performance indexes for the final queries and the dashboard.
-- The before/after EXPLAIN ANALYZE evidence is query S5 in
-- queries/sathwika_queries.sql. Safe to re-run.
-- =====================================================================
USE olist;

DROP PROCEDURE IF EXISTS create_index_if_missing;
DELIMITER //
CREATE PROCEDURE create_index_if_missing(IN t VARCHAR(64), IN i VARCHAR(64), IN cols VARCHAR(255))
BEGIN
  -- MySQL 8.0 has no CREATE INDEX IF NOT EXISTS, so check the catalog first
  IF NOT EXISTS (SELECT 1 FROM information_schema.statistics
                 WHERE table_schema = DATABASE() AND table_name = t AND index_name = i) THEN
    SET @s = CONCAT('CREATE INDEX ', i, ' ON ', t, ' (', cols, ')');
    PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  END IF;
END //
DELIMITER ;

CALL create_index_if_missing('order_item', 'idx_item_seller',     'seller_id');              -- seller revenue joins (12x faster)
CALL create_index_if_missing('review',     'idx_review_score',    'score');                  -- star-rating filters (7x faster)
CALL create_index_if_missing('orders',     'idx_orders_status_ts', 'order_status, purchase_ts'); -- dashboard date-range filters

DROP PROCEDURE create_index_if_missing;

-- refresh table statistics after a fresh load so MySQL picks fast join plans
ANALYZE TABLE zip_code, customer, seller, category, product, orders, shipment, order_item, payment, review, order_review;

-- list every secondary index we rely on
SELECT table_name, index_name, GROUP_CONCAT(column_name ORDER BY seq_in_index) AS columns
FROM information_schema.statistics
WHERE table_schema = 'olist' AND index_name <> 'PRIMARY'
GROUP BY table_name, index_name
ORDER BY table_name, index_name;
