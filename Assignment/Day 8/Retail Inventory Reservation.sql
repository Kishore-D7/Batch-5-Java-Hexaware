-- Day 8 | Set 3 - Retail Inventory Reservation
CREATE DATABASE IF NOT EXISTS Day_8;
USE Day_8;

DROP TABLE IF EXISTS order_lines, orders, monthly_sales, products, stock_myisam;
DROP PROCEDURE IF EXISTS sp_reserve_order;
DROP PROCEDURE IF EXISTS sp_release_order;

CREATE TABLE products (
    product_id INT PRIMARY KEY, product_name VARCHAR(50) NOT NULL, category VARCHAR(30) NOT NULL,
    stock INT NOT NULL CHECK (stock >= 0), price DECIMAL(10,2) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE orders (
    order_id INT PRIMARY KEY AUTO_INCREMENT, customer_name VARCHAR(50) NOT NULL,
    order_date DATE NOT NULL, status ENUM('RESERVED','CANCELLED') NOT NULL DEFAULT 'RESERVED'
) ENGINE=InnoDB;
CREATE TABLE order_lines (
    line_id INT PRIMARY KEY AUTO_INCREMENT, order_id INT NOT NULL, product_id INT NOT NULL, quantity INT NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id), FOREIGN KEY (product_id) REFERENCES products(product_id)
) ENGINE=InnoDB;
CREATE TABLE monthly_sales (
    product_id INT NOT NULL, sales_month DATE NOT NULL, units INT NOT NULL,
    PRIMARY KEY (product_id, sales_month), FOREIGN KEY (product_id) REFERENCES products(product_id)
);

INSERT INTO products VALUES
(1,'Laptop','Electronics',10,42000),(2,'Monitor','Electronics',25,10000),(3,'Tablet','Electronics',4,18000),
(4,'Camera','Electronics',8,30000),(5,'Mouse','Accessories',100,400),(6,'Keyboard','Accessories',40,750),
(7,'Headphones','Accessories',15,1800),(8,'Webcam','Accessories',60,2200);
INSERT INTO monthly_sales VALUES
(1,'2026-10-01',12),(1,'2026-11-01',15),(1,'2026-12-01',11),(2,'2026-10-01',8),(2,'2026-11-01',9),(2,'2026-12-01',14),
(3,'2026-10-01',5),(3,'2026-11-01',7),(3,'2026-12-01',6),(4,'2026-10-01',2),(4,'2026-11-01',3),(4,'2026-12-01',4),
(5,'2026-10-01',50),(5,'2026-11-01',70),(5,'2026-12-01',65),(6,'2026-10-01',30),(6,'2026-11-01',28),(6,'2026-12-01',35),
(7,'2026-10-01',20),(7,'2026-11-01',22),(7,'2026-12-01',18),(8,'2026-10-01',10),(8,'2026-11-01',9),(8,'2026-12-01',12);

-- Task 1: reserve stock, insert order and lines atomically
DELIMITER //
CREATE PROCEDURE sp_reserve_order(IN p_customer VARCHAR(50), IN p_prod1 INT, IN p_qty1 INT, IN p_prod2 INT, IN p_qty2 INT)
BEGIN
    DECLARE v_order INT;
    DECLARE v_msg TEXT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SELECT CONCAT('ROLLED BACK: ', v_msg) AS result;
    END;
    START TRANSACTION;
    INSERT INTO orders (customer_name, order_date) VALUES (p_customer, CURDATE());
    SET v_order = LAST_INSERT_ID();

    UPDATE products SET stock = stock - p_qty1 WHERE product_id = p_prod1 AND stock >= p_qty1;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock for first product';
    END IF;
    INSERT INTO order_lines (order_id, product_id, quantity) VALUES (v_order, p_prod1, p_qty1);

    UPDATE products SET stock = stock - p_qty2 WHERE product_id = p_prod2 AND stock >= p_qty2;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock for second product';
    END IF;
    INSERT INTO order_lines (order_id, product_id, quantity) VALUES (v_order, p_prod2, p_qty2);
    COMMIT;
    SELECT CONCAT('RESERVED order ', v_order) AS result;
END //

-- Release the stock when payment fails
CREATE PROCEDURE sp_release_order(IN p_order INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    UPDATE orders SET status = 'CANCELLED' WHERE order_id = p_order AND status = 'RESERVED';
    IF ROW_COUNT() = 1 THEN
        UPDATE products p JOIN order_lines l ON l.product_id = p.product_id
        SET p.stock = p.stock + l.quantity WHERE l.order_id = p_order;
    END IF;
    COMMIT;
END //
DELIMITER ;

CALL sp_reserve_order('Kishore', 1, 2, 5, 3);

-- Rollback proof: Laptop is reduced first, then Tablet fails; nothing must change
SELECT product_id, product_name, stock FROM products WHERE product_id IN (1, 3);
SELECT COUNT(*) AS orders_before FROM orders;
CALL sp_reserve_order('Arun', 1, 1, 3, 50);
SELECT product_id, product_name, stock FROM products WHERE product_id IN (1, 3);
SELECT COUNT(*) AS orders_after FROM orders;

-- Payment failure releases the stock
CALL sp_release_order(1);
SELECT * FROM orders;
SELECT product_id, product_name, stock FROM products WHERE product_id IN (1, 5);

-- Task 2: products with stock below their category average (correlated subquery)
SELECT p.product_name, p.category, p.stock
FROM products p
WHERE p.stock < (SELECT AVG(x.stock) FROM products x WHERE x.category = p.category);

-- Task 3: top three products by sales in each category (CTE + ROW_NUMBER)
WITH totals AS (
    SELECT p.category, p.product_name, SUM(m.units * p.price) AS sales_value
    FROM products p JOIN monthly_sales m ON m.product_id = p.product_id
    GROUP BY p.category, p.product_id, p.product_name
), ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY category ORDER BY sales_value DESC) AS rn FROM totals
)
SELECT category, rn, product_name, sales_value FROM ranked WHERE rn <= 3 ORDER BY category, rn;

-- Task 4: month-on-month change with LAG and LEAD
SELECT p.product_name, DATE_FORMAT(m.sales_month, '%b %Y') AS sales_month, m.units,
       LAG(m.units)  OVER w AS previous_units,
       m.units - LAG(m.units) OVER w AS change_from_previous,
       LEAD(m.units) OVER w AS next_units
FROM monthly_sales m JOIN products p ON p.product_id = m.product_id
WINDOW w AS (PARTITION BY m.product_id ORDER BY m.sales_month)
ORDER BY m.product_id, m.sales_month;

/* Task 5: ACID in this scenario
   Atomicity   : Arun's order failed on Tablet, so the Laptop deduction and the order row were also undone.
   Consistency : CHECK (stock >= 0) and the foreign keys never allow negative stock or a line without an order.
   Isolation   : while one customer is reserving the last Laptops, the row lock taken by UPDATE makes a
                 second customer wait, so the same unit is not sold twice.
   Durability  : after COMMIT the reservation survives a server restart (InnoDB redo log).
*/

-- A non-transactional table (MyISAM) breaks atomicity: ROLLBACK cannot undo the change
CREATE TABLE stock_myisam (product_id INT PRIMARY KEY, stock INT NOT NULL) ENGINE=MyISAM;
INSERT INTO stock_myisam VALUES (1, 10);
START TRANSACTION;
UPDATE stock_myisam SET stock = stock - 2 WHERE product_id = 1;
ROLLBACK;
SHOW WARNINGS;                -- warns that the non-transactional change could not be rolled back
SELECT * FROM stock_myisam;   -- stock stays 8: the deduction was NOT rolled back
