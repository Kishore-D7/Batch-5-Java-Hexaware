-- Day 7 | Set 3 - Retail Returns and Refunds
CREATE DATABASE IF NOT EXISTS Day_7;
USE Day_7;

DROP TABLE IF EXISTS refunds, product_returns, sales, store_employees, retail_products, retail_customers, stores;

CREATE TABLE stores (store_id INT PRIMARY KEY, store_name VARCHAR(50) NOT NULL, region VARCHAR(20) NOT NULL);
CREATE TABLE retail_customers (customer_id INT PRIMARY KEY, customer_name VARCHAR(50) NOT NULL);
CREATE TABLE retail_products (product_id INT PRIMARY KEY, product_name VARCHAR(50) NOT NULL);
CREATE TABLE store_employees (
    emp_id INT PRIMARY KEY, emp_name VARCHAR(50) NOT NULL, store_id INT NOT NULL, manager_id INT,
    FOREIGN KEY (store_id) REFERENCES stores(store_id),
    FOREIGN KEY (manager_id) REFERENCES store_employees(emp_id)
);
CREATE TABLE sales (
    sale_id INT PRIMARY KEY, store_id INT NOT NULL, customer_id INT NOT NULL, product_id INT NOT NULL,
    quantity INT NOT NULL, amount DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (store_id) REFERENCES stores(store_id),
    FOREIGN KEY (customer_id) REFERENCES retail_customers(customer_id),
    FOREIGN KEY (product_id) REFERENCES retail_products(product_id)
);
CREATE TABLE product_returns (
    return_id INT PRIMARY KEY, sale_id INT NOT NULL, quantity INT NOT NULL,
    FOREIGN KEY (sale_id) REFERENCES sales(sale_id)
);
-- return_id may be NULL (goodwill refund without a return)
CREATE TABLE refunds (
    refund_id INT PRIMARY KEY, return_id INT, store_id INT NOT NULL, amount DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (return_id) REFERENCES product_returns(return_id),
    FOREIGN KEY (store_id) REFERENCES stores(store_id)
);

INSERT INTO stores VALUES (1,'Salem Store','South'),(2,'Chennai Store','South'),(3,'Kochi Store','South'),
(4,'Pune Store','West'),(5,'Mumbai Store','West');
INSERT INTO retail_customers VALUES (1,'Kishore'),(2,'Arun'),(3,'Priya'),(4,'Rahul'),(5,'Divya'),(6,'Manoj');
INSERT INTO retail_products VALUES (1,'Shirt'),(2,'Shoes'),(3,'Watch'),(4,'Bag'),(5,'Cap');
INSERT INTO store_employees VALUES (1,'Meena',1,NULL),(2,'Suresh',1,1),(3,'Farhan',2,1),(4,'Anita',4,1),(5,'John',4,4);
INSERT INTO sales VALUES
(1,1,1,1,10,5000),(2,1,2,2,5,10000),(3,2,3,3,4,12000),(4,2,4,1,20,10000),(5,3,5,4,8,6400),
(6,4,1,2,10,20000),(7,4,2,3,2,6000),(8,5,3,4,15,12000),(9,5,4,5,30,6000);
INSERT INTO product_returns VALUES (1,1,1),(2,2,2),(3,3,1),(4,5,1),(5,6,1),(6,8,3),(7,4,1);
INSERT INTO refunds VALUES
(1,1,1,500),(2,2,1,4000),(3,3,2,3000),(4,4,3,800),(5,5,4,2000),(6,6,5,2400),(7,NULL,2,250);

-- Q1. Products with a return rate above 10 percent
SELECT p.product_name, SUM(s.quantity) AS sold, IFNULL(SUM(r.qty), 0) AS returned,
       ROUND(100 * IFNULL(SUM(r.qty), 0) / SUM(s.quantity), 2) AS return_rate_pct
FROM retail_products p
INNER JOIN sales s ON s.product_id = p.product_id
LEFT JOIN (SELECT sale_id, SUM(quantity) AS qty FROM product_returns GROUP BY sale_id) r ON r.sale_id = s.sale_id
GROUP BY p.product_id, p.product_name
HAVING return_rate_pct > 10;

-- Q2. Customers with returns but no refund
SELECT c.customer_name, pr.return_id
FROM product_returns pr
INNER JOIN sales s ON s.sale_id = pr.sale_id
INNER JOIN retail_customers c ON c.customer_id = s.customer_id
LEFT JOIN refunds rf ON rf.return_id = pr.return_id
WHERE rf.refund_id IS NULL;

-- Q3. Stores with the highest refund value
SELECT st.store_name, SUM(rf.amount) AS refund_value
FROM stores st INNER JOIN refunds rf ON rf.store_id = st.store_id
GROUP BY st.store_id, st.store_name
ORDER BY refund_value DESC LIMIT 3;

-- Q4. Employees and their managers
SELECT e.emp_name AS employee, IFNULL(m.emp_name, 'No manager') AS manager
FROM store_employees e LEFT JOIN store_employees m ON m.emp_id = e.manager_id;

-- Q5. Products never returned
SELECT p.product_name FROM retail_products p
WHERE NOT EXISTS (SELECT 1 FROM sales s INNER JOIN product_returns r ON r.sale_id = s.sale_id
                  WHERE s.product_id = p.product_id);

-- Q6. Refunds issued without a return (goodwill)
SELECT rf.refund_id, st.store_name, rf.amount
FROM refunds rf INNER JOIN stores st ON st.store_id = rf.store_id
WHERE rf.return_id IS NULL;

-- Q7. Customers who never returned anything
SELECT c.customer_name FROM retail_customers c
WHERE NOT EXISTS (SELECT 1 FROM sales s INNER JOIN product_returns r ON r.sale_id = s.sale_id
                  WHERE s.customer_id = c.customer_id);

-- Q8. Net sales per store
SELECT st.store_name, s.gross, IFNULL(r.refunded, 0) AS refunded, s.gross - IFNULL(r.refunded, 0) AS net_sales
FROM stores st
INNER JOIN (SELECT store_id, SUM(amount) AS gross FROM sales GROUP BY store_id) s ON s.store_id = st.store_id
LEFT JOIN (SELECT store_id, SUM(amount) AS refunded FROM refunds GROUP BY store_id) r ON r.store_id = st.store_id;

-- Q9. NOT IN pitfall. Goal: returns that have no refund.
-- refunds.return_id contains a NULL, so "x NOT IN (..., NULL)" is never TRUE: result is EMPTY.
SELECT return_id FROM product_returns
WHERE return_id NOT IN (SELECT return_id FROM refunds);
-- Correct version with NOT EXISTS
SELECT pr.return_id FROM product_returns pr
WHERE NOT EXISTS (SELECT 1 FROM refunds rf WHERE rf.return_id = pr.return_id);

-- Q10. ANY / ALL: compare each store's refund with the other stores in its region
WITH store_refunds AS (
    SELECT st.store_id, st.store_name, st.region, IFNULL(SUM(rf.amount), 0) AS total
    FROM stores st LEFT JOIN refunds rf ON rf.store_id = st.store_id
    GROUP BY st.store_id, st.store_name, st.region)
SELECT a.store_name, a.region, a.total,
       IF(a.total > ANY (SELECT b.total FROM store_refunds b WHERE b.region = a.region AND b.store_id <> a.store_id),
          'YES', 'NO') AS above_any_other,
       IF(a.total > ALL (SELECT b.total FROM store_refunds b WHERE b.region = a.region AND b.store_id <> a.store_id),
          'YES', 'NO') AS above_all_others
FROM store_refunds a
ORDER BY a.region, a.total DESC;

-- Nested subquery 1: customers who bought the most expensive product sale
SELECT customer_name FROM retail_customers
WHERE customer_id IN (SELECT customer_id FROM sales
                      WHERE amount = (SELECT MAX(amount) FROM sales));

-- Nested subquery 2: stores whose refunds exceed the average store refund
SELECT store_name FROM stores
WHERE store_id IN (
    SELECT store_id FROM refunds GROUP BY store_id
    HAVING SUM(amount) > (SELECT AVG(t.total)
                          FROM (SELECT SUM(amount) AS total FROM refunds GROUP BY store_id) t));

/* IF DATA GREW 100 TIMES
Q1  Pre-aggregate returns into a daily summary table; index sales(product_id), product_returns(sale_id).
Q2  Index refunds(return_id); restrict to a date range and add a return_date column.
Q3  Index refunds(store_id, amount) so the sum is read from the index; cache in a summary table.
Q4  Index manager_id (the foreign key already creates it); paginate the output.
Q5  Keep NOT EXISTS; index sales(product_id) so the probe stops at the first return.
Q6  Index refunds(return_id); MySQL can find the NULL entries through it.
Q7  Keep NOT EXISTS; index sales(customer_id); process customers in batches.
Q8  Aggregate before joining (already done); maintain monthly totals per store.
Q9  Keep NOT EXISTS with an index on refunds(return_id); make NOT NULL columns where possible.
Q10 Materialise store totals in a summary or temporary table with an index on region, or use
    window functions (MAX/MIN OVER PARTITION BY region) to avoid repeated subqueries.
General: check plans with EXPLAIN ANALYZE and partition large fact tables by date where suitable
(note that partitioned InnoDB tables cannot have foreign keys).
*/
