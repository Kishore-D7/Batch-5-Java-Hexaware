-- Day 6 | Set 2 - Insurance Policy Reporting
CREATE DATABASE IF NOT EXISTS Day_6;
USE Day_6;

DROP TABLE IF EXISTS claims, premiums, policies, agents, ins_products, ins_customers;

CREATE TABLE ins_customers (
    customer_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_name VARCHAR(100) NOT NULL,
    date_of_birth DATE NOT NULL
);
CREATE TABLE ins_products (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(50) NOT NULL
);
CREATE TABLE agents (
    agent_id INT PRIMARY KEY AUTO_INCREMENT,
    agent_name VARCHAR(100) NOT NULL
);
CREATE TABLE policies (
    policy_id INT PRIMARY KEY AUTO_INCREMENT,
    policy_number VARCHAR(20) NOT NULL UNIQUE,
    customer_id INT NOT NULL,
    product_id INT NOT NULL,
    agent_id INT NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    status ENUM('ACTIVE','EXPIRED','CANCELLED') NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES ins_customers(customer_id),
    FOREIGN KEY (product_id) REFERENCES ins_products(product_id),
    FOREIGN KEY (agent_id) REFERENCES agents(agent_id)
);
CREATE TABLE premiums (
    premium_id INT PRIMARY KEY AUTO_INCREMENT,
    policy_id INT NOT NULL,
    amount DECIMAL(12,2) NOT NULL,
    paid_date DATE NOT NULL,
    FOREIGN KEY (policy_id) REFERENCES policies(policy_id)
);
CREATE TABLE claims (
    claim_id INT PRIMARY KEY AUTO_INCREMENT,
    policy_id INT NOT NULL,
    claim_amount DECIMAL(12,2) NOT NULL,
    claim_date DATE NOT NULL,
    FOREIGN KEY (policy_id) REFERENCES policies(policy_id)
);

INSERT INTO ins_customers (customer_name, date_of_birth) VALUES
('Kishore','2002-04-10'),('Arun','1990-06-15'),('Priya','1985-01-20'),
('Rahul','1972-11-05'),('Divya','1960-08-30'),('Manoj','1996-02-14');
INSERT INTO ins_products (product_name) VALUES ('Health'),('Motor'),('Life'),('Travel');
INSERT INTO agents (agent_name) VALUES ('Suresh'),('Lakshmi'),('Farhan'),('Meena'),('John'),('Anita');
INSERT INTO policies (policy_number, customer_id, product_id, agent_id, start_date, end_date, status) VALUES
('HLT-2026-0001',1,1,1,'2026-01-10','2027-01-09','ACTIVE'),
('MTR-2026-0002',1,2,2,'2026-02-01','2027-01-31','ACTIVE'),
('LIF-2026-0003',2,3,3,'2026-03-15','2036-03-14','ACTIVE'),
('HLT-2026-0004',3,1,4,'2026-01-20','2027-01-19','ACTIVE'),
('MTR-2026-0005',3,2,1,'2026-06-01','2027-05-31','ACTIVE'),
('TRV-2026-0006',4,4,5,'2026-10-05','2027-01-04','ACTIVE'),
('LIF-2025-0007',5,3,2,'2025-05-01','2035-04-30','ACTIVE'),
('HLT-2025-0008',5,1,6,'2025-11-01','2026-10-31','EXPIRED'),
('MTR-2026-0009',6,2,3,'2026-11-12','2027-11-11','ACTIVE'),
('HLT-2026-0010',6,1,1,'2026-11-25','2027-11-24','ACTIVE');
INSERT INTO premiums (policy_id, amount, paid_date) VALUES
(1,12000,'2026-01-10'),(2,8000,'2026-02-01'),(3,25000,'2026-03-15'),(4,15000,'2026-01-20'),(5,9000,'2026-06-01'),
(6,3000,'2026-10-05'),(7,30000,'2025-05-01'),(8,11000,'2025-11-01'),(9,7500,'2026-11-12'),(10,14000,'2026-11-25');
INSERT INTO claims (policy_id, claim_amount, claim_date) VALUES
(1,9000,'2026-05-02'),(4,22000,'2026-07-10'),(2,3000,'2026-08-18'),(5,14000,'2026-09-09'),(8,10000,'2026-04-04'),(7,5000,'2026-02-20');

SET @today = '2026-12-28';

-- Q1. Policies expiring in the next 30 days.
-- INNER JOIN: a policy always has a customer. Policy number is masked with CONCAT + SUBSTRING.
SELECT CONCAT(SUBSTRING(p.policy_number, 1, 4), '****-', SUBSTRING(p.policy_number, -4)) AS masked_policy,
       c.customer_name, p.end_date, DATEDIFF(p.end_date, @today) AS days_left
FROM policies p
INNER JOIN ins_customers c ON c.customer_id = p.customer_id
WHERE p.status = 'ACTIVE'
  AND p.end_date BETWEEN @today AND DATE_ADD(@today, INTERVAL 30 DAY)
ORDER BY p.end_date;

-- Q2. Premium per product. LEFT JOIN keeps products that have no policy or premium.
SELECT pr.product_name, COUNT(DISTINCT p.policy_id) AS policy_count, IFNULL(SUM(pm.amount), 0) AS total_premium
FROM ins_products pr
LEFT JOIN policies p ON p.product_id = pr.product_id
LEFT JOIN premiums pm ON pm.policy_id = p.policy_id
GROUP BY pr.product_id, pr.product_name
ORDER BY total_premium DESC;

-- Q3. Customers with more than one active policy. INNER JOIN: only customers who hold policies matter.
SELECT c.customer_name, COUNT(*) AS active_policies
FROM ins_customers c
INNER JOIN policies p ON p.customer_id = c.customer_id
WHERE p.status = 'ACTIVE'
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(*) > 1;

-- Q4. Claim ratio per product (claims / premium). Totals are built separately to avoid double counting.
-- LEFT JOIN keeps products without claims (ratio 0).
SELECT pr.product_name, pm.total_premium, IFNULL(cl.total_claims, 0) AS total_claims,
       ROUND(100 * IFNULL(cl.total_claims, 0) / pm.total_premium, 2) AS claim_ratio_pct
FROM ins_products pr
INNER JOIN (SELECT p.product_id, SUM(x.amount) AS total_premium
            FROM premiums x INNER JOIN policies p ON p.policy_id = x.policy_id
            GROUP BY p.product_id) pm ON pm.product_id = pr.product_id
LEFT JOIN (SELECT p.product_id, SUM(x.claim_amount) AS total_claims
           FROM claims x INNER JOIN policies p ON p.policy_id = x.policy_id
           GROUP BY p.product_id) cl ON cl.product_id = pr.product_id
ORDER BY claim_ratio_pct DESC;

-- Q4b. Products with claim ratio above 60 percent (GROUP BY + HAVING).
SELECT pr.product_name, ROUND(100 * SUM(IFNULL(cl.claimed, 0)) / SUM(pm.paid), 2) AS claim_ratio_pct
FROM policies p
INNER JOIN ins_products pr ON pr.product_id = p.product_id
INNER JOIN (SELECT policy_id, SUM(amount) AS paid FROM premiums GROUP BY policy_id) pm ON pm.policy_id = p.policy_id
LEFT JOIN (SELECT policy_id, SUM(claim_amount) AS claimed FROM claims GROUP BY policy_id) cl ON cl.policy_id = p.policy_id
GROUP BY pr.product_id, pr.product_name
HAVING claim_ratio_pct > 60;

-- Q5. Policies without claims. LEFT JOIN + IS NULL finds policies with no matching claim.
SELECT p.policy_number, p.status
FROM policies p
LEFT JOIN claims c ON c.policy_id = p.policy_id
WHERE c.claim_id IS NULL;

-- Q6. Average premium by age band. INNER JOIN: only paid premiums are averaged.
SELECT CASE
         WHEN TIMESTAMPDIFF(YEAR, c.date_of_birth, @today) < 30 THEN '18-29'
         WHEN TIMESTAMPDIFF(YEAR, c.date_of_birth, @today) < 45 THEN '30-44'
         WHEN TIMESTAMPDIFF(YEAR, c.date_of_birth, @today) < 60 THEN '45-59'
         ELSE '60+'
       END AS age_band,
       ROUND(AVG(pm.amount), 2) AS avg_premium
FROM ins_customers c
INNER JOIN policies p ON p.customer_id = c.customer_id
INNER JOIN premiums pm ON pm.policy_id = p.policy_id
GROUP BY age_band
ORDER BY age_band;

-- Q7. Monthly new policies, shown for every product.
-- CROSS JOIN builds all month x product combinations, LEFT JOIN then counts (zero included).
SELECT m.policy_month, pr.product_name, COUNT(p.policy_id) AS new_policies
FROM (SELECT DISTINCT DATE_FORMAT(start_date, '%Y-%m') AS policy_month
      FROM policies WHERE start_date >= '2026-10-01') m
CROSS JOIN ins_products pr
LEFT JOIN policies p ON p.product_id = pr.product_id AND DATE_FORMAT(p.start_date, '%Y-%m') = m.policy_month
GROUP BY m.policy_month, pr.product_id, pr.product_name
ORDER BY m.policy_month, pr.product_id;

-- Q8. Top 5 agents by premium. INNER JOIN: agents without premium cannot be in the top 5.
SELECT a.agent_name, SUM(pm.amount) AS total_premium
FROM agents a
INNER JOIN policies p ON p.agent_id = a.agent_id
INNER JOIN premiums pm ON pm.policy_id = p.policy_id
GROUP BY a.agent_id, a.agent_name
ORDER BY total_premium DESC
LIMIT 5;
