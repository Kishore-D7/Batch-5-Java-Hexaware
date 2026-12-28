-- Day 8 | Set 1 - Bank Funds Transfer
CREATE DATABASE IF NOT EXISTS Day_8;
USE Day_8;

DROP TABLE IF EXISTS account_txn, accounts;
DROP PROCEDURE IF EXISTS sp_transfer;

CREATE TABLE accounts (
    account_id INT PRIMARY KEY, holder VARCHAR(50) NOT NULL,
    balance DECIMAL(12,2) NOT NULL, status ENUM('ACTIVE','FROZEN') NOT NULL DEFAULT 'ACTIVE'
) ENGINE=InnoDB;
CREATE TABLE account_txn (
    txn_id INT PRIMARY KEY AUTO_INCREMENT, account_id INT NOT NULL, txn_date DATE NOT NULL,
    txn_type ENUM('DEBIT','CREDIT','FEE') NOT NULL, amount DECIMAL(12,2) NOT NULL,
    FOREIGN KEY (account_id) REFERENCES accounts(account_id)
) ENGINE=InnoDB;

INSERT INTO accounts VALUES (1,'Kishore',25000,'ACTIVE'),(2,'Arun',15000,'ACTIVE'),(3,'Priya',5000,'FROZEN');
INSERT INTO account_txn (account_id, txn_date, txn_type, amount) VALUES
(1,'2026-12-01','CREDIT',30000),(1,'2026-12-05','DEBIT',5000),(2,'2026-12-02','CREDIT',15000),(3,'2026-12-03','CREDIT',5000);

-- Task 1 and 2: transfer with validation, COMMIT and ROLLBACK.
-- p_force_fail = 1 raises an error AFTER the debit, to prove the rollback.
DELIMITER //
CREATE PROCEDURE sp_transfer(IN p_from INT, IN p_to INT, IN p_amount DECIMAL(12,2), IN p_force_fail BOOLEAN)
BEGIN
    DECLARE v_balance DECIMAL(12,2);
    DECLARE v_status VARCHAR(10);
    DECLARE v_to_status VARCHAR(10);
    DECLARE v_msg TEXT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SELECT CONCAT('ROLLED BACK: ', v_msg) AS result;
    END;

    START TRANSACTION;
    -- lock both rows in id order to avoid deadlocks
    SELECT COUNT(*) INTO @locked FROM accounts WHERE account_id IN (p_from, p_to) FOR UPDATE;
    SELECT balance, status INTO v_balance, v_status FROM accounts WHERE account_id = p_from;
    SELECT status INTO v_to_status FROM accounts WHERE account_id = p_to;

    IF @locked <> 2 OR p_amount <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid account or amount';
    END IF;
    IF v_status <> 'ACTIVE' OR v_to_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Account is not active';
    END IF;
    IF v_balance < p_amount THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient balance';
    END IF;

    UPDATE accounts SET balance = balance - p_amount WHERE account_id = p_from;
    INSERT INTO account_txn (account_id, txn_date, txn_type, amount) VALUES (p_from, CURDATE(), 'DEBIT', p_amount);

    IF p_force_fail THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Deliberate failure after debit';
    END IF;

    UPDATE accounts SET balance = balance + p_amount WHERE account_id = p_to;
    INSERT INTO account_txn (account_id, txn_date, txn_type, amount) VALUES (p_to, CURDATE(), 'CREDIT', p_amount);
    COMMIT;
    SELECT 'COMMITTED' AS result;
END //
DELIMITER ;

-- Successful transfer
CALL sp_transfer(1, 2, 2000, FALSE);
SELECT * FROM accounts;

-- Rollback evidence: balances before and after are identical
SELECT * FROM accounts;
CALL sp_transfer(1, 2, 3000, TRUE);
SELECT * FROM accounts;

-- Validation failures
CALL sp_transfer(1, 2, 999999, FALSE);
CALL sp_transfer(3, 1, 100, FALSE);

-- Task 3: SAVEPOINT - undo only the fee posting and keep the transfer
START TRANSACTION;
UPDATE accounts SET balance = balance - 1000 WHERE account_id = 1;
UPDATE accounts SET balance = balance + 1000 WHERE account_id = 2;
INSERT INTO account_txn (account_id, txn_date, txn_type, amount) VALUES
(1, CURDATE(), 'DEBIT', 1000), (2, CURDATE(), 'CREDIT', 1000);
SAVEPOINT before_fee;
UPDATE accounts SET balance = balance - 50 WHERE account_id = 1;
INSERT INTO account_txn (account_id, txn_date, txn_type, amount) VALUES (1, CURDATE(), 'FEE', 50);
SELECT * FROM accounts WHERE account_id = 1;
ROLLBACK TO SAVEPOINT before_fee;
COMMIT;
SELECT * FROM accounts;

-- Task 4: monthly statement with a CTE, ROW_NUMBER and LAG
WITH running AS (
    SELECT txn_id, account_id, txn_date, txn_type, amount,
           SUM(IF(txn_type = 'CREDIT', amount, -amount))
               OVER (PARTITION BY account_id ORDER BY txn_date, txn_id) AS balance_after
    FROM account_txn
)
SELECT account_id,
       ROW_NUMBER() OVER (PARTITION BY account_id ORDER BY txn_date, txn_id) AS line_no,
       txn_date, txn_type, amount,
       LAG(balance_after, 1, 0) OVER (PARTITION BY account_id ORDER BY txn_date, txn_id) AS previous_balance,
       balance_after
FROM running
ORDER BY account_id, line_no;

-- Task 5a: autocommit
SELECT @@autocommit;
UPDATE accounts SET balance = balance + 1 WHERE account_id = 2;
ROLLBACK;  -- no effect: autocommit = 1 already saved the change
SELECT balance FROM accounts WHERE account_id = 2;
SET autocommit = 0;
UPDATE accounts SET balance = balance + 100 WHERE account_id = 2;
ROLLBACK;  -- change is undone
SELECT balance FROM accounts WHERE account_id = 2;
SET autocommit = 1;

/* Task 5b: ISOLATION LEVEL EXPERIMENT (open two query tabs)
   Session A: SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
              START TRANSACTION;
              SELECT balance FROM accounts WHERE account_id = 1;   -- first read
   Session B: UPDATE accounts SET balance = balance + 500 WHERE account_id = 1;
   Session A: SELECT balance FROM accounts WHERE account_id = 1;   -- NEW value (non-repeatable read)
              COMMIT;
   Repeat with REPEATABLE READ: the second read in session A shows the SAME value as the first,
   because InnoDB reads from the snapshot taken at the first read.

   ISOLATION NOTE
   READ COMMITTED  : every SELECT takes a new snapshot; never sees uncommitted data.
   REPEATABLE READ : (InnoDB default) one snapshot per transaction. Use SELECT ... FOR UPDATE
                     when the value read will be used to update money.
   Real results of this experiment are in the Output folder.
*/
