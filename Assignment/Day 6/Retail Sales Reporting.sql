-- Day 6 | Set 1 - Retail Sales Reporting
CREATE DATABASE IF NOT EXISTS Day_6;
USE Day_6;

DROP TABLE IF EXISTS payments, order_items, orders, products, retail_customers;

CREATE TABLE retail_customers (
    customer_id INT PRIMARY KEY AUTO_INCREMENT,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    city VARCHAR(50) NOT NULL,
    referral_code VARCHAR(10)
);
CREATE TABLE products (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(100) NOT NULL,
    category VARCHAR(50) NOT NULL,
    price DECIMAL(10,2) NOT NULL
);
CREATE TABLE orders (
    order_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_id INT NOT NULL,
    order_date DATE NOT NULL,
    discount DECIMAL(10,2),
    FOREIGN KEY (customer_id) REFERENCES retail_customers(customer_id)
);
CREATE TABLE order_items (
    item_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES products(product_id)
);
CREATE TABLE payments (
    payment_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    payment_date DATE NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

INSERT INTO retail_customers (first_name, last_name, city, referral_code) VALUES
('Kishore','Kumar','Salem','REF01'),('Arun','Raj','Chennai',NULL),('Priya','Sharma','Chennai','REF02'),
('Rahul','Verma','Coimbatore',NULL),('Divya','Nair','Salem','REF03'),('Manoj','Das','Madurai',NULL),
('Sneha','Iyer','Madurai',NULL);
INSERT INTO products (product_name, category, price) VALUES
('Laptop','Electronics',42000),('Mouse','Accessories',400),('Keyboard','Accessories',750),
('Monitor','Electronics',10000),('Printer','Office',7000),('Headphones','Accessories',1800),('Office Chair','Furniture',5500);
INSERT INTO orders (customer_id, order_date, discount) VALUES
(1,'2026-09-05',500),(1,'2026-10-02',NULL),(1,'2026-10-18',200),(1,'2026-11-11',NULL),
(2,'2026-09-12',NULL),(2,'2026-10-18',100),(3,'2026-10-25',NULL),(3,'2026-11-03',300),
(3,'2026-11-20',NULL),(3,'2026-12-01',NULL),(4,'2026-11-11',NULL),(5,'2026-12-10',250);
INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
(1,1,1,42000),(1,2,2,400),(2,4,1,10000),(3,3,2,750),(3,2,1,400),(4,6,1,1800),
(5,5,1,7000),(6,1,1,42000),(6,3,1,750),(7,7,2,5500),(8,4,2,10000),(9,2,5,400),
(10,6,2,1800),(11,5,1,7000),(11,2,1,400),(12,7,1,5500),(12,3,1,750);
INSERT INTO payments (order_id, amount, payment_date) VALUES
(1,42300,'2026-09-05'),(2,10000,'2026-10-02'),(3,1700,'2026-10-19'),(5,7000,'2026-09-12'),
(6,42650,'2026-10-18'),(7,11000,'2026-10-26'),(8,19700,'2026-11-03'),(10,3600,'2026-12-01'),(12,6000,'2026-12-10');

-- Q1. Top 5 products by revenue
SELECT p.product_id, p.product_name, SUM(oi.quantity * oi.unit_price) AS revenue
FROM order_items oi
INNER JOIN products p ON p.product_id = oi.product_id
GROUP BY p.product_id, p.product_name
ORDER BY revenue DESC
LIMIT 5;

-- Q2. Month-wise sales
SELECT DATE_FORMAT(o.order_date, '%Y-%m') AS sales_month,
       COUNT(DISTINCT o.order_id) AS total_orders,
       SUM(oi.quantity * oi.unit_price) AS gross_sales
FROM orders o
INNER JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY sales_month
ORDER BY sales_month;

-- Q3. Customers with more than three orders (HAVING)
SELECT c.customer_id, CONCAT(UPPER(c.last_name), ', ', c.first_name) AS customer_name,
       COUNT(o.order_id) AS order_count,
       DATEDIFF('2026-12-28', MAX(o.order_date)) AS days_since_last_order
FROM retail_customers c
INNER JOIN orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.first_name, c.last_name
HAVING COUNT(o.order_id) > 3;

-- Q4. Average basket value per city
SELECT UPPER(c.city) AS city, COUNT(*) AS orders_count, ROUND(AVG(b.basket_value), 2) AS avg_basket_value
FROM (SELECT order_id, SUM(quantity * unit_price) AS basket_value
      FROM order_items GROUP BY order_id) b
INNER JOIN orders o ON o.order_id = b.order_id
INNER JOIN retail_customers c ON c.customer_id = o.customer_id
GROUP BY c.city
ORDER BY avg_basket_value DESC;

-- Q5. Orders without payment (LEFT JOIN)
SELECT o.order_id, DATE_FORMAT(o.order_date, '%d %b %Y') AS ordered_on,
       CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
       DATEDIFF('2026-12-28', o.order_date) AS days_unpaid
FROM orders o
INNER JOIN retail_customers c ON c.customer_id = o.customer_id
LEFT JOIN payments p ON p.order_id = o.order_id
WHERE p.payment_id IS NULL;

-- Q6. Customers with no orders
SELECT c.customer_id, CONCAT(c.first_name, ' ', c.last_name) AS customer_name, c.city
FROM retail_customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL;

-- Q7. Revenue share by product category
SELECT p.category, SUM(oi.quantity * oi.unit_price) AS revenue,
       CONCAT(ROUND(100 * SUM(oi.quantity * oi.unit_price) /
             (SELECT SUM(quantity * unit_price) FROM order_items), 2), '%') AS revenue_share
FROM order_items oi
INNER JOIN products p ON p.product_id = oi.product_id
GROUP BY p.category
ORDER BY revenue DESC;

-- Q8. Day with the highest sales
SELECT DATE_FORMAT(o.order_date, '%W, %d %M %Y') AS best_day, SUM(oi.quantity * oi.unit_price) AS total_sales
FROM orders o
INNER JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_date
ORDER BY total_sales DESC
LIMIT 1;

-- NULL behaviour. discount is NULL for several orders:
--   COUNT(*) counts every row; COUNT(discount) skips NULLs;
--   SUM and AVG also skip NULLs, so AVG(discount) divides by the non-NULL rows only.
SELECT COUNT(*) AS all_rows, COUNT(discount) AS non_null_discounts, SUM(discount) AS total_discount,
       ROUND(AVG(discount), 2) AS avg_ignoring_null,
       ROUND(AVG(IFNULL(discount, 0)), 2) AS avg_null_as_zero
FROM orders;

-- WHERE vs HAVING (based on Q3):
--   WHERE filters individual rows BEFORE grouping and cannot use COUNT().
--   HAVING filters groups AFTER aggregation.
-- Here WHERE keeps only orders from 1 October, then HAVING keeps customers with 3 or more of those.
SELECT customer_id, COUNT(*) AS orders_since_october
FROM orders
WHERE order_date >= '2026-10-01'
GROUP BY customer_id
HAVING COUNT(*) >= 3;
