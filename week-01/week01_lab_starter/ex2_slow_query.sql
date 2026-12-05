-- Exercise 2 — SQL optimization
-- Tables:
--   customers(id INT PRIMARY KEY, name VARCHAR(100), city VARCHAR(50))
--   orders(id INT PRIMARY KEY, customer_id INT, total DECIMAL(10,2), created_at DATETIME)
-- orders has ~5,000,000 rows. This query is slow:

SELECT *
FROM orders
WHERE YEAR(created_at) = 2025
  AND customer_id IN (SELECT id FROM customers WHERE city = 'Damascus')
ORDER BY total DESC;

-- Goal: a faster query + the indexes it needs + a short explanation of why it is faster.
