-- Day 6 | Set 3 - Telecom Usage and Billing
CREATE DATABASE IF NOT EXISTS Day_6;
USE Day_6;

DROP TABLE IF EXISTS invoices, call_records, subscribers, plans;

CREATE TABLE plans (
    plan_id INT PRIMARY KEY AUTO_INCREMENT,
    plan_name VARCHAR(50) NOT NULL,
    monthly_fee DECIMAL(10,2) NOT NULL,
    data_limit_mb INT NOT NULL
);
CREATE TABLE subscribers (
    subscriber_id INT PRIMARY KEY AUTO_INCREMENT,
    subscriber_name VARCHAR(100) NOT NULL,
    circle VARCHAR(50) NOT NULL,
    plan_id INT NOT NULL,
    FOREIGN KEY (plan_id) REFERENCES plans(plan_id)
);
CREATE TABLE call_records (
    record_id INT PRIMARY KEY AUTO_INCREMENT,
    subscriber_id INT NOT NULL,
    usage_date DATE NOT NULL,
    call_minutes INT NOT NULL,
    data_mb INT NOT NULL,
    FOREIGN KEY (subscriber_id) REFERENCES subscribers(subscriber_id)
);
CREATE TABLE invoices (
    invoice_id INT PRIMARY KEY AUTO_INCREMENT,
    subscriber_id INT NOT NULL,
    invoice_date DATE NOT NULL,
    due_date DATE NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    paid_date DATE,
    FOREIGN KEY (subscriber_id) REFERENCES subscribers(subscriber_id)
);

INSERT INTO plans (plan_name, monthly_fee, data_limit_mb) VALUES ('Basic',199,2000),('Smart',399,5000),('Max',699,10000);
INSERT INTO subscribers (subscriber_name, circle, plan_id) VALUES
('Kishore','Tamil Nadu',2),('Arun','Tamil Nadu',1),('Priya','Karnataka',3),('Rahul','Karnataka',2),
('Divya','Kerala',1),('Manoj','Kerala',3),('Sneha','Tamil Nadu',2),('Vikram','Karnataka',1),
('Anu','Kerala',2),('Ravi','Tamil Nadu',3),('Nila','Tamil Nadu',1),('Imran','Karnataka',2);
INSERT INTO call_records (subscriber_id, usage_date, call_minutes, data_mb) VALUES
(1,'2026-12-02',120,3200),(1,'2026-12-15',90,2500),(2,'2026-12-03',60,2400),(3,'2026-12-04',300,7000),
(4,'2026-12-05',150,1800),(5,'2026-12-06',45,900),(6,'2026-12-07',210,11500),(7,'2026-12-08',80,4100),
(8,'2026-12-09',30,2600),(9,'2026-12-10',95,3000),(10,'2026-12-11',400,8000),(11,'2026-12-12',20,500);
INSERT INTO invoices (subscriber_id, invoice_date, due_date, amount, paid_date) VALUES
(1,'2026-10-01','2026-10-15',399,'2026-10-10'),(2,'2026-10-01','2026-10-15',199,NULL),
(3,'2026-11-01','2026-11-15',699,'2026-11-14'),(4,'2026-11-01','2026-11-15',399,NULL),
(5,'2026-11-01','2026-11-15',199,'2026-11-12'),(6,'2026-12-01','2026-12-15',699,NULL),
(7,'2026-12-01','2026-12-15',399,'2026-12-09'),(10,'2026-12-10','2026-12-30',699,NULL);

SET @today = '2026-12-28';

-- Q1. Total call minutes per plan
SELECT pl.plan_name, IFNULL(SUM(cr.call_minutes), 0) AS total_minutes
FROM plans pl
LEFT JOIN subscribers s ON s.plan_id = pl.plan_id
LEFT JOIN call_records cr ON cr.subscriber_id = s.subscriber_id
GROUP BY pl.plan_id, pl.plan_name;

-- Q2. Subscribers exceeding their data limit (this month)
SELECT s.subscriber_name, pl.plan_name, pl.data_limit_mb, SUM(cr.data_mb) AS used_mb,
       SUM(cr.data_mb) - pl.data_limit_mb AS excess_mb
FROM subscribers s
INNER JOIN plans pl ON pl.plan_id = s.plan_id
INNER JOIN call_records cr ON cr.subscriber_id = s.subscriber_id
WHERE cr.usage_date BETWEEN '2026-12-01' AND '2026-12-31'
GROUP BY s.subscriber_id, s.subscriber_name, pl.plan_name, pl.data_limit_mb
HAVING used_mb > pl.data_limit_mb;

-- Q3. Month-wise billed and collected revenue
SELECT DATE_FORMAT(invoice_date, '%b %Y') AS bill_month, SUM(amount) AS billed,
       SUM(CASE WHEN paid_date IS NOT NULL THEN amount ELSE 0 END) AS collected
FROM invoices
GROUP BY DATE_FORMAT(invoice_date, '%Y-%m'), bill_month
ORDER BY DATE_FORMAT(invoice_date, '%Y-%m');

-- Q4. Invoices overdue by more than 15 days, with formatted invoice number and status
SELECT CONCAT('INV-', DATE_FORMAT(i.invoice_date, '%Y%m'), '-', LPAD(i.invoice_id, 4, '0')) AS invoice_no,
       s.subscriber_name, i.amount, DATE_FORMAT(i.due_date, '%d-%m-%Y') AS due_on,
       DATEDIFF(@today, i.due_date) AS days_overdue, 'OVERDUE' AS due_status
FROM invoices i
INNER JOIN subscribers s ON s.subscriber_id = i.subscriber_id
WHERE i.paid_date IS NULL AND DATEDIFF(@today, i.due_date) > 15;

-- Q4b. Due-date status of every invoice
SELECT CONCAT('INV-', DATE_FORMAT(invoice_date, '%Y%m'), '-', LPAD(invoice_id, 4, '0')) AS invoice_no,
       CASE
         WHEN paid_date IS NOT NULL THEN 'PAID'
         WHEN due_date >= @today THEN 'NOT YET DUE'
         WHEN DATEDIFF(@today, due_date) > 15 THEN 'OVERDUE > 15 DAYS'
         ELSE 'OVERDUE'
       END AS due_status
FROM invoices;

-- Q5. Subscribers with no usage
SELECT s.subscriber_id, s.subscriber_name, s.circle
FROM subscribers s
LEFT JOIN call_records cr ON cr.subscriber_id = s.subscriber_id
WHERE cr.record_id IS NULL;

-- Q6. ARPU (average billed revenue per subscriber) by circle
SELECT s.circle, COUNT(DISTINCT s.subscriber_id) AS subscribers,
       ROUND(IFNULL(SUM(i.amount), 0) / COUNT(DISTINCT s.subscriber_id), 2) AS arpu
FROM subscribers s
LEFT JOIN invoices i ON i.subscriber_id = s.subscriber_id
GROUP BY s.circle
ORDER BY arpu DESC;

-- Q7. Plan popularity
SELECT pl.plan_name, COUNT(s.subscriber_id) AS subscribers,
       ROUND(100 * COUNT(s.subscriber_id) / (SELECT COUNT(*) FROM subscribers), 1) AS share_pct
FROM plans pl
LEFT JOIN subscribers s ON s.plan_id = pl.plan_id
GROUP BY pl.plan_id, pl.plan_name
ORDER BY subscribers DESC;

-- Q8. Top 10 data consumers
SELECT UPPER(s.subscriber_name) AS subscriber_name, SUM(cr.data_mb) AS total_mb,
       ROUND(SUM(cr.data_mb) / 1024, 2) AS total_gb
FROM subscribers s
INNER JOIN call_records cr ON cr.subscriber_id = s.subscriber_id
GROUP BY s.subscriber_id, s.subscriber_name
ORDER BY total_mb DESC
LIMIT 10;

-- NULL effect: Imran has no usage rows, so his total is NULL.
-- AVG ignores that NULL (divides by 11, not 12). IFNULL / COALESCE counts him as 0.
SELECT COUNT(*) AS subscribers, COUNT(u.total_mb) AS with_usage, SUM(u.total_mb) AS sum_mb,
       ROUND(AVG(u.total_mb), 2) AS avg_ignoring_null,
       ROUND(AVG(IFNULL(u.total_mb, 0)), 2) AS avg_with_ifnull,
       ROUND(AVG(COALESCE(u.total_mb, 0)), 2) AS avg_with_coalesce
FROM subscribers s
LEFT JOIN (SELECT subscriber_id, SUM(data_mb) AS total_mb FROM call_records GROUP BY subscriber_id) u
       ON u.subscriber_id = s.subscriber_id;

-- Revenue per plan and circle (JOIN + GROUP BY + aggregate)
SELECT pl.plan_name, s.circle, COUNT(i.invoice_id) AS invoices, SUM(i.amount) AS revenue
FROM invoices i
INNER JOIN subscribers s ON s.subscriber_id = i.subscriber_id
INNER JOIN plans pl ON pl.plan_id = s.plan_id
GROUP BY pl.plan_name, s.circle
ORDER BY pl.plan_name, s.circle;
