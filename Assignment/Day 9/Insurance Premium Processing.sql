-- Day 9 | Set 2 - Insurance Premium Processing
CREATE DATABASE IF NOT EXISTS Day_9;
USE Day_9;

DROP VIEW IF EXISTS vw_policy_due;
DROP PROCEDURE IF EXISTS sp_renew_policy;
DROP PROCEDURE IF EXISTS sp_lapse_policies;
DROP FUNCTION IF EXISTS fn_premium_with_no_claim_discount;
DROP TABLE IF EXISTS lapse_log, renewal_audit, pol_claims, policies, pol_customers;

CREATE TABLE pol_customers (
    customer_id INT PRIMARY KEY, customer_name VARCHAR(50) NOT NULL, city VARCHAR(50) NOT NULL,
    pan_no VARCHAR(10) NOT NULL, phone VARCHAR(10) NOT NULL          -- sensitive
);
CREATE TABLE policies (
    policy_id INT PRIMARY KEY, customer_id INT NOT NULL, premium DECIMAL(10,2) NOT NULL,
    claim_free_years INT NOT NULL, end_date DATE NOT NULL, premium_due_date DATE NOT NULL,
    status ENUM('ACTIVE','LAPSED','CANCELLED') NOT NULL DEFAULT 'ACTIVE',
    FOREIGN KEY (customer_id) REFERENCES pol_customers(customer_id)
);
CREATE TABLE pol_claims (
    claim_id INT PRIMARY KEY, policy_id INT NOT NULL, claim_status ENUM('PENDING','SETTLED') NOT NULL,
    FOREIGN KEY (policy_id) REFERENCES policies(policy_id)
);
CREATE TABLE renewal_audit (
    audit_id INT PRIMARY KEY AUTO_INCREMENT, policy_id INT, old_premium DECIMAL(10,2), new_premium DECIMAL(10,2),
    changed_by VARCHAR(100), changed_at DATETIME
);
CREATE TABLE lapse_log (
    log_id INT PRIMARY KEY AUTO_INCREMENT, policy_id INT, old_status VARCHAR(10), new_status VARCHAR(10), logged_at DATETIME
);

INSERT INTO pol_customers VALUES
(1,'Kishore','Salem','ABCDE1234F','9000000001'),(2,'Arun','Chennai','BCDEF2345G','9000000002'),
(3,'Priya','Madurai','CDEFG3456H','9000000003');
INSERT INTO policies VALUES
(101,1,12000,3,DATE_ADD(CURDATE(), INTERVAL 10 DAY),DATE_ADD(CURDATE(), INTERVAL 10 DAY),'ACTIVE'),
(102,2,15000,0,DATE_ADD(CURDATE(), INTERVAL 20 DAY),DATE_ADD(CURDATE(), INTERVAL 20 DAY),'ACTIVE'),
(103,3,9000,1,DATE_ADD(CURDATE(), INTERVAL 90 DAY),DATE_SUB(CURDATE(), INTERVAL 45 DAY),'ACTIVE'),
(104,1,7000,2,DATE_ADD(CURDATE(), INTERVAL 120 DAY),DATE_SUB(CURDATE(), INTERVAL 60 DAY),'ACTIVE'),
(105,2,11000,6,DATE_ADD(CURDATE(), INTERVAL 25 DAY),DATE_ADD(CURDATE(), INTERVAL 25 DAY),'ACTIVE');
INSERT INTO pol_claims VALUES (1,102,'PENDING'),(2,101,'SETTLED');

-- Task 1: policies due in 30 days, without PAN and phone
CREATE VIEW vw_policy_due AS
SELECT p.policy_id, c.customer_name, c.city, p.premium, p.premium_due_date,
       DATEDIFF(p.premium_due_date, CURDATE()) AS days_left
FROM policies p JOIN pol_customers c ON c.customer_id = p.customer_id
WHERE p.status = 'ACTIVE' AND p.premium_due_date BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 30 DAY);
SELECT * FROM vw_policy_due;

-- Task 3: 5% discount per claim-free year, at most 25%
DELIMITER //
CREATE FUNCTION fn_premium_with_no_claim_discount(p_premium DECIMAL(10,2), p_years INT) RETURNS DECIMAL(10,2)
DETERMINISTIC NO SQL
BEGIN
    RETURN ROUND(p_premium * (1 - LEAST(p_years * 5, 25) / 100), 2);
END //

-- Tasks 2 and 5: renewal with validation, audit row, exit handler and INOUT counter
CREATE PROCEDURE sp_renew_policy(IN p_policy INT, INOUT p_count INT)
BEGIN
    DECLARE v_status VARCHAR(10) DEFAULT NULL;
    DECLARE v_old, v_new DECIMAL(10,2);
    DECLARE v_years INT;
    DECLARE v_msg TEXT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SELECT CONCAT('Policy ', p_policy, ' not renewed: ', v_msg) AS result;
    END;
    START TRANSACTION;
    SELECT status, premium, claim_free_years INTO v_status, v_old, v_years
    FROM policies WHERE policy_id = p_policy FOR UPDATE;

    IF v_status IS NULL OR v_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Policy is not active';
    END IF;
    IF EXISTS (SELECT 1 FROM pol_claims WHERE policy_id = p_policy AND claim_status = 'PENDING') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Policy has a pending claim';
    END IF;

    SET v_new = fn_premium_with_no_claim_discount(v_old, v_years);
    UPDATE policies SET premium = v_new, end_date = DATE_ADD(end_date, INTERVAL 1 YEAR),
           premium_due_date = DATE_ADD(premium_due_date, INTERVAL 1 YEAR)
    WHERE policy_id = p_policy;
    INSERT INTO renewal_audit (policy_id, old_premium, new_premium, changed_by, changed_at)
    VALUES (p_policy, v_old, v_new, USER(), NOW());
    COMMIT;
    SET p_count = p_count + 1;
    SELECT CONCAT('Policy ', p_policy, ' renewed') AS result;
END //

-- Task 4: cursor that lapses policies unpaid beyond a 30-day grace period
CREATE PROCEDURE sp_lapse_policies()
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_policy INT;
    DECLARE cur CURSOR FOR
        SELECT policy_id FROM policies
        WHERE status = 'ACTIVE' AND premium_due_date < DATE_SUB(CURDATE(), INTERVAL 30 DAY);
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    OPEN cur;
    read_loop: LOOP
        FETCH cur INTO v_policy;
        IF v_done THEN LEAVE read_loop; END IF;
        UPDATE policies SET status = 'LAPSED' WHERE policy_id = v_policy;
        INSERT INTO lapse_log (policy_id, old_status, new_status, logged_at) VALUES (v_policy, 'ACTIVE', 'LAPSED', NOW());
    END LOOP;
    CLOSE cur;
    COMMIT;
END //
DELIMITER ;

-- Report using the function
SELECT policy_id, premium, claim_free_years,
       fn_premium_with_no_claim_discount(premium, claim_free_years) AS renewal_premium
FROM policies;

SET @processed = 0;
CALL sp_renew_policy(101, @processed);   -- renewed
CALL sp_renew_policy(102, @processed);   -- rejected: pending claim
CALL sp_renew_policy(105, @processed);   -- renewed
CALL sp_renew_policy(999, @processed);   -- rejected: no such policy
SELECT @processed AS policies_processed;
SELECT * FROM renewal_audit;

CALL sp_lapse_policies();
SELECT policy_id, status FROM policies;
SELECT * FROM lapse_log;

-- Reset, then the set-based rewrite
UPDATE policies SET status = 'ACTIVE' WHERE policy_id IN (103, 104);
DELETE FROM lapse_log;
START TRANSACTION;
INSERT INTO lapse_log (policy_id, old_status, new_status, logged_at)
SELECT policy_id, 'ACTIVE', 'LAPSED', NOW() FROM policies
WHERE status = 'ACTIVE' AND premium_due_date < DATE_SUB(CURDATE(), INTERVAL 30 DAY);
UPDATE policies SET status = 'LAPSED'
WHERE status = 'ACTIVE' AND premium_due_date < DATE_SUB(CURDATE(), INTERVAL 30 DAY);
COMMIT;
SELECT policy_id, status FROM policies;
SELECT * FROM lapse_log;

/* COMPARISON NOTE
Cursor    : one UPDATE and one INSERT per policy; easy to add per-row rules, slower on large data.
Set-based : two statements in one transaction; shorter and faster. Log first, then update,
            because after the update the rows no longer match status = 'ACTIVE'.
*/
