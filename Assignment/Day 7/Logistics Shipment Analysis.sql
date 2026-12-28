-- Day 7 | Set 1 - Logistics Shipment Analysis
CREATE DATABASE IF NOT EXISTS Day_7;
USE Day_7;

DROP TABLE IF EXISTS delivery_events, shipments, hub_employees, carriers, log_customers, hubs;

CREATE TABLE hubs (hub_id INT PRIMARY KEY, hub_name VARCHAR(50) NOT NULL);
CREATE TABLE carriers (carrier_id INT PRIMARY KEY, carrier_name VARCHAR(50) NOT NULL);
CREATE TABLE log_customers (customer_id INT PRIMARY KEY, customer_name VARCHAR(50) NOT NULL);
CREATE TABLE hub_employees (
    emp_id INT PRIMARY KEY, emp_name VARCHAR(50) NOT NULL, hub_id INT, supervisor_id INT,
    FOREIGN KEY (hub_id) REFERENCES hubs(hub_id),
    FOREIGN KEY (supervisor_id) REFERENCES hub_employees(emp_id)
);
CREATE TABLE shipments (
    shipment_id INT PRIMARY KEY,
    customer_id INT NOT NULL, carrier_id INT, origin_hub_id INT NOT NULL, dest_hub_id INT NOT NULL,
    ship_date DATE NOT NULL, promised_date DATE NOT NULL, delivered_date DATE,
    shipping_cost DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES log_customers(customer_id),
    FOREIGN KEY (carrier_id) REFERENCES carriers(carrier_id),
    FOREIGN KEY (origin_hub_id) REFERENCES hubs(hub_id),
    FOREIGN KEY (dest_hub_id) REFERENCES hubs(hub_id)
);
CREATE TABLE delivery_events (
    event_id INT PRIMARY KEY AUTO_INCREMENT, shipment_id INT NOT NULL,
    event_type VARCHAR(20) NOT NULL, event_date DATE NOT NULL,
    FOREIGN KEY (shipment_id) REFERENCES shipments(shipment_id)
);

INSERT INTO hubs VALUES (1,'Chennai'),(2,'Bengaluru'),(3,'Hyderabad'),(4,'Kochi');
INSERT INTO carriers VALUES (1,'BlueDart'),(2,'Delhivery'),(3,'DTDC'),(4,'Ekart');
INSERT INTO log_customers VALUES (1,'Kishore'),(2,'Arun'),(3,'Priya'),(4,'Rahul'),(5,'Divya');
INSERT INTO hub_employees VALUES
(1,'Meena',1,NULL),(2,'Suresh',1,1),(3,'Farhan',2,1),(4,'Anita',3,1),(5,'John',2,3);
INSERT INTO shipments VALUES
(101,1,1,1,2,'2026-12-01','2026-12-04','2026-12-04',500),
(102,1,2,2,3,'2026-12-02','2026-12-05','2026-12-10',750),
(103,1,3,3,1,'2026-12-03','2026-12-06','2026-12-07',620),
(104,2,2,1,3,'2026-12-05','2026-12-08','2026-12-12',900),
(105,2,1,1,4,'2026-12-06','2026-12-10','2026-12-09',1100),
(106,3,3,2,1,'2026-12-08','2026-12-11','2026-12-11',430),
(107,3,2,2,4,'2026-12-10','2026-12-13','2026-12-19',980),
(108,4,1,3,2,'2026-12-12','2026-12-15','2026-12-18',670),
(109,4,NULL,1,2,'2026-12-20','2026-12-24',NULL,350),
(110,1,1,1,4,'2026-12-14','2026-12-18','2026-12-18',1250),
(111,2,3,2,3,'2026-12-15','2026-12-18','2026-12-19',560),
(112,3,2,3,4,'2026-12-16','2026-12-19','2026-12-23',800);
INSERT INTO delivery_events (shipment_id, event_type, event_date)
SELECT shipment_id, 'PICKED_UP', ship_date FROM shipments;
INSERT INTO delivery_events (shipment_id, event_type, event_date)
SELECT shipment_id, 'DELIVERED', delivered_date FROM shipments WHERE delivered_date IS NOT NULL;

-- Q1. Shipments delayed by more than two days, with carrier names (INNER JOIN)
SELECT s.shipment_id, c.carrier_name, DATEDIFF(s.delivered_date, s.promised_date) AS delay_days
FROM shipments s INNER JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE DATEDIFF(s.delivered_date, s.promised_date) > 2;

-- Q2. Hubs with no outbound shipments (LEFT JOIN)
SELECT h.hub_name FROM hubs h
LEFT JOIN shipments s ON s.origin_hub_id = h.hub_id
WHERE s.shipment_id IS NULL;

-- Q3. Employees with their supervisors (SELF JOIN)
SELECT e.emp_name AS employee, IFNULL(m.emp_name, 'No supervisor') AS supervisor
FROM hub_employees e LEFT JOIN hub_employees m ON m.emp_id = e.supervisor_id;

-- Q4. All carriers and their shipment count, including unused carriers (RIGHT JOIN)
SELECT c.carrier_name, COUNT(s.shipment_id) AS shipments
FROM shipments s RIGHT JOIN carriers c ON c.carrier_id = s.carrier_id
GROUP BY c.carrier_id, c.carrier_name;

-- Q5. Shipments not yet assigned to a carrier (LEFT JOIN)
SELECT s.shipment_id, s.ship_date FROM shipments s
LEFT JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE c.carrier_id IS NULL;

-- Q6. Customers who have never shipped (LEFT JOIN)
SELECT cu.customer_name FROM log_customers cu
LEFT JOIN shipments s ON s.customer_id = cu.customer_id
WHERE s.shipment_id IS NULL;

-- Q7. Route of every shipment (INNER JOIN to hubs twice)
SELECT s.shipment_id, o.hub_name AS origin, d.hub_name AS destination
FROM shipments s
INNER JOIN hubs o ON o.hub_id = s.origin_hub_id
INNER JOIN hubs d ON d.hub_id = s.dest_hub_id
ORDER BY s.shipment_id;

-- Q8. Shipments with no DELIVERED event (LEFT JOIN with the filter in ON)
SELECT s.shipment_id FROM shipments s
LEFT JOIN delivery_events e ON e.shipment_id = s.shipment_id AND e.event_type = 'DELIVERED'
WHERE e.event_id IS NULL;

-- Q9. Pairs of employees working in the same hub (SELF JOIN)
SELECT a.emp_name AS employee_1, b.emp_name AS employee_2, h.hub_name
FROM hub_employees a
INNER JOIN hub_employees b ON a.hub_id = b.hub_id AND a.emp_id < b.emp_id
INNER JOIN hubs h ON h.hub_id = a.hub_id;

-- Q10. Revenue per customer and carrier (INNER JOIN)
SELECT cu.customer_name, c.carrier_name, SUM(s.shipping_cost) AS total_cost
FROM shipments s
INNER JOIN log_customers cu ON cu.customer_id = s.customer_id
INNER JOIN carriers c ON c.carrier_id = s.carrier_id
GROUP BY cu.customer_name, c.carrier_name
ORDER BY total_cost DESC;

-- IN + NOT EXISTS: customers who shipped to every destination hub used by the network
SELECT cu.customer_name FROM log_customers cu
WHERE cu.customer_id IN (SELECT customer_id FROM shipments)
  AND NOT EXISTS (
      SELECT 1 FROM hubs h
      WHERE NOT EXISTS (SELECT 1 FROM shipments s
                        WHERE s.customer_id = cu.customer_id AND s.dest_hub_id = h.hub_id));

-- EXISTS: customers having at least one late shipment
SELECT customer_name FROM log_customers cu
WHERE EXISTS (SELECT 1 FROM shipments s
              WHERE s.customer_id = cu.customer_id AND s.delivered_date > s.promised_date);

-- Carriers whose average delay is above the overall average
SELECT c.carrier_name, ROUND(AVG(DATEDIFF(s.delivered_date, s.promised_date)), 2) AS avg_delay
FROM carriers c INNER JOIN shipments s ON s.carrier_id = c.carrier_id
GROUP BY c.carrier_id, c.carrier_name
HAVING AVG(DATEDIFF(s.delivered_date, s.promised_date)) >
       (SELECT AVG(DATEDIFF(delivered_date, promised_date)) FROM shipments);

-- ANY: shipments costlier than ANY shipment from Hyderabad (i.e. above the minimum)
SELECT shipment_id, shipping_cost FROM shipments
WHERE shipping_cost > ANY (SELECT shipping_cost FROM shipments WHERE origin_hub_id = 3);

-- ALL: shipments costlier than ALL shipments from Hyderabad (i.e. above the maximum)
SELECT shipment_id, shipping_cost FROM shipments
WHERE shipping_cost > ALL (SELECT shipping_cost FROM shipments WHERE origin_hub_id = 3);

-- Rewrite 1: subquery ...
EXPLAIN ANALYZE SELECT customer_name FROM log_customers
WHERE customer_id IN (SELECT customer_id FROM shipments WHERE shipping_cost > 900);
-- ... as a join (DISTINCT needed to remove duplicates)
EXPLAIN ANALYZE SELECT DISTINCT cu.customer_name FROM log_customers cu
INNER JOIN shipments s ON s.customer_id = cu.customer_id WHERE s.shipping_cost > 900;

-- Rewrite 2: subquery ...
EXPLAIN ANALYZE SELECT hub_name FROM hubs
WHERE hub_id NOT IN (SELECT origin_hub_id FROM shipments);
-- ... as a join
EXPLAIN ANALYZE SELECT h.hub_name FROM hubs h
LEFT JOIN shipments s ON s.origin_hub_id = h.hub_id WHERE s.shipment_id IS NULL;

-- Readability and speed:
--   IN / NOT IN reads closer to the business question and returns no duplicates.
--   MySQL turns IN into a semijoin and NOT IN (on NOT NULL columns) into an antijoin,
--   so the plans above are very close. With only 12 rows the timing differences are noise;
--   compare the plan shape, and repeat on large data before claiming one is faster.
--   In our test run: rewrite 1 was slightly quicker as a subquery (no de-duplication step),
--   rewrite 2 was slightly quicker as a join (no materialisation). Both differ by microseconds.

-- Nested subquery: second-highest shipping cost per origin hub
SELECT h.hub_name, s.shipping_cost AS second_highest_cost
FROM shipments s INNER JOIN hubs h ON h.hub_id = s.origin_hub_id
WHERE s.shipping_cost = (
    SELECT MAX(x.shipping_cost) FROM shipments x
    WHERE x.origin_hub_id = s.origin_hub_id
      AND x.shipping_cost < (SELECT MAX(y.shipping_cost) FROM shipments y
                             WHERE y.origin_hub_id = s.origin_hub_id));

/* JOIN CHOICE TABLE
| Q  | Join              | Why                                                  |
|----|-------------------|------------------------------------------------------|
| 1  | INNER             | Only delayed shipments that have a carrier           |
| 2  | LEFT              | Keep every hub, then find those with no match        |
| 3  | SELF + LEFT       | Supervisor is in the same table; keep the top boss   |
| 4  | RIGHT             | Keep every carrier, even with zero shipments         |
| 5  | LEFT              | Keep every shipment, find missing carrier            |
| 6  | LEFT              | Keep every customer, find missing shipments          |
| 7  | INNER (twice)     | Origin and destination always exist                  |
| 8  | LEFT              | Missing event must still show the shipment           |
| 9  | SELF INNER        | Match rows of one table; a.id < b.id avoids repeats  |
| 10 | INNER             | Only shipments with both customer and carrier        |
*/
