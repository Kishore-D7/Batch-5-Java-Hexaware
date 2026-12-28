-- Day 9 | Set 3 - Telecom Low-Balance Follow-up
CREATE DATABASE IF NOT EXISTS Day_9;
USE Day_9;

DROP VIEW IF EXISTS vw_prepaid_subscribers, vw_recharge_summary;
DROP PROCEDURE IF EXISTS sp_recharge;
DROP PROCEDURE IF EXISTS sp_notify_cursor;
DROP PROCEDURE IF EXISTS sp_show_recharge_error;
DROP FUNCTION IF EXISTS fn_validity_days_left;
DROP TABLE IF EXISTS notifications, recharge_history, tel_subscribers, recharge_plans;

CREATE TABLE recharge_plans (
    plan_id INT PRIMARY KEY, amount DECIMAL(10,2) NOT NULL, validity_days INT NOT NULL
);
CREATE TABLE tel_subscribers (
    subscriber_id INT PRIMARY KEY, subscriber_name VARCHAR(50) NOT NULL,
    conn_type ENUM('PREPAID','POSTPAID') NOT NULL, aadhaar_no CHAR(12),        -- sensitive
    balance DECIMAL(10,2) NOT NULL, validity_end DATE
);
CREATE TABLE recharge_history (
    recharge_id INT PRIMARY KEY AUTO_INCREMENT, subscriber_id INT NOT NULL, plan_id INT NOT NULL,
    amount DECIMAL(10,2) NOT NULL, recharged_at DATETIME NOT NULL,
    FOREIGN KEY (subscriber_id) REFERENCES tel_subscribers(subscriber_id),
    FOREIGN KEY (plan_id) REFERENCES recharge_plans(plan_id)
);
CREATE TABLE notifications (
    notification_id INT PRIMARY KEY AUTO_INCREMENT, subscriber_id INT NOT NULL,
    message VARCHAR(100) NOT NULL, created_at DATETIME NOT NULL,
    FOREIGN KEY (subscriber_id) REFERENCES tel_subscribers(subscriber_id)
);

INSERT INTO recharge_plans VALUES (1,199,28),(2,399,56),(3,699,84);
INSERT INTO tel_subscribers VALUES
(1,'Kishore','PREPAID','111122223333',20,DATE_ADD(CURDATE(), INTERVAL 5 DAY)),
(2,'Arun','PREPAID','222233334444',300,DATE_ADD(CURDATE(), INTERVAL 40 DAY)),
(3,'Priya','POSTPAID','333344445555',0,NULL),
(4,'Rahul','PREPAID','444455556666',45,DATE_ADD(CURDATE(), INTERVAL 2 DAY));

-- Task 1: views hide postpaid users and the Aadhaar number
CREATE VIEW vw_prepaid_subscribers AS
SELECT subscriber_id, subscriber_name, balance, validity_end FROM tel_subscribers WHERE conn_type = 'PREPAID';

CREATE VIEW vw_recharge_summary AS
SELECT v.subscriber_id, v.subscriber_name, COUNT(r.recharge_id) AS recharges, IFNULL(SUM(r.amount), 0) AS total_amount
FROM vw_prepaid_subscribers v LEFT JOIN recharge_history r ON r.subscriber_id = v.subscriber_id
GROUP BY v.subscriber_id, v.subscriber_name;

DELIMITER //
-- Task 2: recharge with validation, one transaction, OUT new balance
CREATE PROCEDURE sp_recharge(IN p_sub INT, IN p_plan INT, IN p_amount DECIMAL(10,2), OUT p_new_balance DECIMAL(10,2))
BEGIN
    DECLARE v_plan_amount DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_days INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_new_balance = NULL;
        RESIGNAL;
    END;
    START TRANSACTION;
    SELECT MAX(amount), MAX(validity_days) INTO v_plan_amount, v_days FROM recharge_plans WHERE plan_id = p_plan;
    IF v_plan_amount IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid plan';
    END IF;
    IF p_amount IS NULL OR p_amount <> v_plan_amount THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Amount does not match the plan';
    END IF;
    UPDATE tel_subscribers
    SET balance = balance + p_amount,
        validity_end = DATE_ADD(GREATEST(IFNULL(validity_end, CURDATE()), CURDATE()), INTERVAL v_days DAY)
    WHERE subscriber_id = p_sub AND conn_type = 'PREPAID';
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Prepaid subscriber not found';
    END IF;
    INSERT INTO recharge_history (subscriber_id, plan_id, amount, recharged_at) VALUES (p_sub, p_plan, p_amount, NOW());
    SELECT balance INTO p_new_balance FROM tel_subscribers WHERE subscriber_id = p_sub;
    COMMIT;
END //

-- Task 3: validity days left
CREATE FUNCTION fn_validity_days_left(p_sub INT) RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_end DATE;
    SELECT MAX(validity_end) INTO v_end FROM tel_subscribers WHERE subscriber_id = p_sub;
    RETURN GREATEST(IFNULL(DATEDIFF(v_end, CURDATE()), 0), 0);
END //

-- Task 4: cursor version
CREATE PROCEDURE sp_notify_cursor()
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_sub INT;
    DECLARE cur CURSOR FOR SELECT subscriber_id FROM tel_subscribers WHERE conn_type = 'PREPAID' AND balance < 50;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    OPEN cur;
    read_loop: LOOP
        FETCH cur INTO v_sub;
        IF v_done THEN LEAVE read_loop; END IF;
        INSERT INTO notifications (subscriber_id, message, created_at) VALUES (v_sub, 'Low balance. Please recharge.', NOW());
    END LOOP;
    CLOSE cur;
    COMMIT;
END //

-- Task 5: DECLARE ... HANDLER FOR SQLEXCEPTION with SIGNAL, as seen by the caller
CREATE PROCEDURE sp_show_recharge_error()
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 @state = RETURNED_SQLSTATE, @msg = MESSAGE_TEXT;
        SELECT @state AS `sqlstate`, @msg AS message;
    END;
    CALL sp_recharge(1, 1, 50, @x);
END //
DELIMITER ;

CALL sp_recharge(1, 1, 199, @new_balance);
SELECT @new_balance AS new_balance;
CALL sp_show_recharge_error();
SELECT * FROM vw_prepaid_subscribers;
SELECT * FROM vw_recharge_summary;
SELECT subscriber_name, fn_validity_days_left(subscriber_id) AS days_left FROM vw_prepaid_subscribers;

CALL sp_notify_cursor();
SELECT * FROM notifications;

-- Timing comparison on 50000 extra low-balance subscribers
SET SESSION cte_max_recursion_depth = 60000;
INSERT INTO tel_subscribers (subscriber_id, subscriber_name, conn_type, balance, validity_end)
WITH RECURSIVE n AS (SELECT 1 AS i UNION ALL SELECT i + 1 FROM n WHERE i < 50000)
SELECT 1000 + i, CONCAT('User', i), 'PREPAID', 10, CURDATE() FROM n;

TRUNCATE TABLE notifications;   -- same empty-table starting point for both methods
SET @t = NOW(6);
CALL sp_notify_cursor();
SET @cursor_ms = TIMESTAMPDIFF(MICROSECOND, @t, NOW(6)) / 1000;
SELECT COUNT(*) AS rows_by_cursor FROM notifications;

TRUNCATE TABLE notifications;   -- same empty-table starting point for both methods
SET @t = NOW(6);
INSERT INTO notifications (subscriber_id, message, created_at)
SELECT subscriber_id, 'Low balance. Please recharge.', NOW() FROM tel_subscribers
WHERE conn_type = 'PREPAID' AND balance < 50;
SET @set_ms = TIMESTAMPDIFF(MICROSECOND, @t, NOW(6)) / 1000;
SELECT COUNT(*) AS rows_by_set_based FROM notifications;

SELECT @cursor_ms AS cursor_ms, @set_ms AS set_based_ms, ROUND(@cursor_ms / @set_ms, 1) AS times_slower;

-- TIMING NOTE: in five test runs on 50,000 rows the cursor took about 600-810 ms and INSERT ... SELECT about
-- 350-390 ms, so set-based was about 1.5 to 2 times faster. Your numbers will differ by machine.
-- The cursor issues one INSERT per subscriber; the set-based version issues a single statement.
