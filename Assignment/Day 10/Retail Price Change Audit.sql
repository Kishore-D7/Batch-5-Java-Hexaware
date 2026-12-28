CREATE DATABASE Day_10;
USE Day_10;

CREATE TABLE product_price (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(100) NOT NULL,
    cost_price DECIMAL(10,2) NOT NULL,
    selling_price DECIMAL(10,2) NOT NULL
);
INSERT INTO product_price
(product_name, cost_price, selling_price)
VALUES
('Laptop', 35000.00, 42000.00),
('Mouse', 250.00, 400.00),
('Keyboard', 500.00, 750.00),
('Monitor', 8000.00, 10000.00),
('Printer', 5500.00, 7000.00),
('Headphones', 1200.00, 1800.00),
('Webcam', 1500.00, 2200.00);

CREATE TABLE price_audit (
    audit_id INT PRIMARY KEY AUTO_INCREMENT,
    product_id INT,
    old_price DECIMAL(10,2),
    new_price DECIMAL(10,2),
    changed_by VARCHAR(100),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

SELECT * FROM product_price;
SELECT * FROM price_audit;

DELIMITER //
CREATE TRIGGER after_update
AFTER UPDATE ON product_price
FOR EACH ROW
BEGIN
    INSERT INTO price_audit
    (product_id, old_price, new_price, changed_by, changed_at)
    VALUES
    (OLD.product_id,OLD.selling_price,NEW.selling_price,'Kishore',NOW());
END //
DELIMITER ;

DELIMITER //
CREATE TRIGGER before_update
BEFORE UPDATE ON product_price
FOR EACH ROW
BEGIN
    IF NEW.selling_price < OLD.cost_price THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Selling price is lower than cost price. Loss...';
    END IF;
END //
DELIMITER ;

UPDATE product_price
SET selling_price = 45000
WHERE product_id = 1;

UPDATE product_price
SET selling_price = 30000
WHERE product_id = 1;

UPDATE product_price
SET selling_price = selling_price + 500
WHERE product_id IN (1, 2, 3);

SHOW TRIGGERS;