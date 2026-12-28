-- Day 9 | Set 1 - Retail Order Fulfilment
CREATE DATABASE IF NOT EXISTS Day_9;
USE Day_9;

DROP VIEW IF EXISTS vw_order_summary, vw_low_stock;
DROP PROCEDURE IF EXISTS sp_place_order;
DROP PROCEDURE IF EXISTS sp_followup_cursor;
DROP PROCEDURE IF EXISTS sp_show_errors;
DROP FUNCTION IF EXISTS fn_order_total_with_tax;
DROP TABLE IF EXISTS order_followups, order_lines, orders, products, suppliers, ful_customers;

CREATE TABLE suppliers (supplier_id INT PRIMARY KEY, supplier_name VARCHAR(50) NOT NULL);
CREATE TABLE ful_customers (customer_id INT PRIMARY KEY, customer_name VARCHAR(50) NOT NULL);
CREATE TABLE products (
    product_id INT PRIMARY KEY, product_name VARCHAR(50) NOT NULL, supplier_id INT NOT NULL,
    cost_price DECIMAL(10,2) NOT NULL, price DECIMAL(10,2) NOT NULL,
    stock INT NOT NULL, reorder_level INT NOT NULL,
    FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id)
);
CREATE TABLE orders (
    order_id INT PRIMARY KEY AUTO_INCREMENT, customer_id INT NOT NULL, order_date DATE NOT NULL,
    status ENUM('PENDING','SHIPPED') NOT NULL DEFAULT 'PENDING',
    FOREIGN KEY (customer_id) REFERENCES ful_customers(customer_id)
);
CREATE TABLE order_lines (
    line_id INT PRIMARY KEY AUTO_INCREMENT, order_id INT NOT NULL, product_id INT NOT NULL,
    quantity INT NOT NULL, unit_price DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id), FOREIGN KEY (product_id) REFERENCES products(product_id)
);
CREATE TABLE order_followups (
    followup_id INT PRIMARY KEY AUTO_INCREMENT, order_id INT NOT NULL UNIQUE, created_on DATETIME NOT NULL,
    note VARCHAR(100) NOT NULL, FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

INSERT INTO suppliers VALUES (1,'TechSource'),(2,'PeriPlus');
INSERT INTO ful_customers VALUES (1,'Kishore'),(2,'Arun'),(3,'Priya');
INSERT INTO products VALUES
(1,'Laptop',1,35000,42000,10,3),(2,'Mouse',2,250,400,4,10),(3,'Keyboard',2,500,750,30,10),(4,'Monitor',1,8000,10000,2,5);
INSERT INTO orders (customer_id, order_date) VALUES
(1, DATE_SUB(CURDATE(), INTERVAL 10 DAY)), (2, DATE_SUB(CURDATE(), INTERVAL 5 DAY)), (3, CURDATE());
INSERT INTO order_lines (order_id, product_id, quantity, unit_price) VALUES (1,1,1,42000),(2,3,2,750),(3,2,1,400);

-- Task 1: views (cost_price and supplier columns are hidden)
CREATE VIEW vw_order_summary AS
SELECT o.order_id, c.customer_name, o.order_date, o.status, p.product_name, l.quantity, l.unit_price,
       l.quantity * l.unit_price AS line_total
FROM orders o
JOIN ful_customers c ON c.customer_id = o.customer_id
JOIN order_lines l ON l.order_id = o.order_id
JOIN products p ON p.product_id = l.product_id;

-- Updatable single-table view with WITH CHECK OPTION
CREATE VIEW vw_low_stock AS
SELECT product_id, product_name, stock, reorder_level FROM products
WHERE stock <= reorder_level
WITH CHECK OPTION;

SELECT * FROM vw_order_summary;
SELECT * FROM vw_low_stock;
UPDATE vw_low_stock SET stock = 3 WHERE product_id = 4;   -- allowed: row stays in the view
SELECT * FROM vw_low_stock;

-- Task 2: place an order in one transaction (second product is optional: pass NULL, NULL)
DELIMITER //
CREATE PROCEDURE sp_place_order(
    IN p_customer INT, IN p_prod1 INT, IN p_qty1 INT, IN p_prod2 INT, IN p_qty2 INT, OUT p_order_no INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_order_no = NULL;
        RESIGNAL;
    END;
    START TRANSACTION;
    INSERT INTO orders (customer_id, order_date) VALUES (p_customer, CURDATE());
    SET p_order_no = LAST_INSERT_ID();

    UPDATE products SET stock = stock - p_qty1 WHERE product_id = p_prod1 AND stock >= p_qty1 AND p_qty1 > 0;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock or invalid quantity';
    END IF;
    INSERT INTO order_lines (order_id, product_id, quantity, unit_price)
    SELECT p_order_no, product_id, p_qty1, price FROM products WHERE product_id = p_prod1;

    IF p_prod2 IS NOT NULL THEN
        UPDATE products SET stock = stock - p_qty2 WHERE product_id = p_prod2 AND stock >= p_qty2 AND p_qty2 > 0;
        IF ROW_COUNT() = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock or invalid quantity';
        END IF;
        INSERT INTO order_lines (order_id, product_id, quantity, unit_price)
        SELECT p_order_no, product_id, p_qty2, price FROM products WHERE product_id = p_prod2;
    END IF;
    COMMIT;
END //

-- Task 3: stored function
CREATE FUNCTION fn_order_total_with_tax(p_order INT) RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(12,2);
    SELECT IFNULL(SUM(quantity * unit_price), 0) INTO v_total FROM order_lines WHERE order_id = p_order;
    RETURN ROUND(v_total * 1.18, 2);
END //

-- Task 5: how a caller sees SIGNAL SQLSTATE '45000' (and the WITH CHECK OPTION violation)
CREATE PROCEDURE sp_show_errors()
BEGIN
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 @state = RETURNED_SQLSTATE, @no = MYSQL_ERRNO, @msg = MESSAGE_TEXT;
        SELECT @state AS `sqlstate`, @no AS error_no, @msg AS message;
    END;
    UPDATE vw_low_stock SET stock = 500 WHERE product_id = 2;   -- violates CHECK OPTION
    CALL sp_place_order(1, 1, 999, NULL, NULL, @bad);           -- business error
END //
DELIMITER ;

CALL sp_place_order(1, 1, 2, 3, 1, @order_no);
SELECT @order_no AS new_order_number;
CALL sp_show_errors();
-- Called directly, the client shows: ERROR 1644 (45000): Insufficient stock or invalid quantity
SELECT order_id, fn_order_total_with_tax(order_id) AS total_with_tax FROM orders;


-- Task 4: cursor with NOT FOUND handler for orders pending more than three days
DELIMITER //
CREATE PROCEDURE sp_followup_cursor()
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_order INT;
    DECLARE cur CURSOR FOR
        SELECT order_id FROM orders WHERE status = 'PENDING' AND order_date < DATE_SUB(CURDATE(), INTERVAL 3 DAY);
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
    OPEN cur;
    read_loop: LOOP
        FETCH cur INTO v_order;
        IF v_done THEN LEAVE read_loop; END IF;
        INSERT IGNORE INTO order_followups (order_id, created_on, note)
        VALUES (v_order, NOW(), 'Pending more than 3 days');
    END LOOP;
    CLOSE cur;
END //
DELIMITER ;

CALL sp_followup_cursor();
SELECT * FROM order_followups;

-- Set-based rewrite (same result, one statement)
DELETE FROM order_followups;
INSERT INTO order_followups (order_id, created_on, note)
SELECT order_id, NOW(), 'Pending more than 3 days' FROM orders
WHERE status = 'PENDING' AND order_date < DATE_SUB(CURDATE(), INTERVAL 3 DAY);
SELECT * FROM order_followups;

/* CURSOR vs SET-BASED
Cursor    : row by row, more code, one INSERT per order; useful when each row needs its own logic.
Set-based : one statement, atomic, lets the optimiser do the work; preferred for this task.
*/

/* FUNCTION vs PROCEDURE
| Point               | Stored function                 | Stored procedure                  |
|---------------------|---------------------------------|-----------------------------------|
| Returns             | Exactly one value (RETURN)      | OUT/INOUT values and result sets  |
| Called with         | Inside SELECT / WHERE           | CALL                              |
| Parameters          | IN only                         | IN, OUT, INOUT                    |
| COMMIT / ROLLBACK   | Not allowed                     | Allowed                           |
*/
