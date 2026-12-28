CREATE TABLE accounts (
    account_id INT PRIMARY KEY AUTO_INCREMENT,
    account_holder VARCHAR(100) NOT NULL,
    account_type ENUM('SAVINGS', 'CURRENT') NOT NULL,
    balance DECIMAL(12,2) NOT NULL,
    last_txn_date DATE
);
INSERT INTO accounts
(account_holder, account_type, balance, last_txn_date)
VALUES
('Kishore', 'SAVINGS', 25000.00, '2026-12-01'),
('Arun', 'SAVINGS', 15000.00, '2026-12-02'),
('Priya', 'CURRENT', 50000.00, '2026-12-03'),
('Rahul', 'SAVINGS', 8000.00, '2026-12-04'),
('Divya', 'CURRENT', 30000.00, '2026-12-05'),
('Manoj', 'SAVINGS', 12000.00, '2026-12-06');

CREATE TABLE account_transaction (
    transaction_id INT PRIMARY KEY AUTO_INCREMENT,
    account_id INT NOT NULL,
    transaction_type ENUM('DEPOSIT', 'WITHDRAWAL') NOT NULL,
    amount DECIMAL(12,2) NOT NULL,
    transaction_date DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (account_id)
    REFERENCES accounts(account_id)
);
INSERT INTO account_transaction
(account_id, transaction_type, amount)
VALUES
(1, 'DEPOSIT', 5000.00),
(1, 'WITHDRAWAL', 2000.00),
(2, 'DEPOSIT', 3000.00),
(3, 'WITHDRAWAL', 5000.00),
(4, 'DEPOSIT', 1500.00),
(5, 'WITHDRAWAL', 2500.00),
(6, 'DEPOSIT', 4000.00);

CREATE TABLE transaction_audit (
    audit_id INT PRIMARY KEY AUTO_INCREMENT,
    transaction_id INT,
    account_id INT,
    operation_type VARCHAR(20),
    old_amount DECIMAL(12,2),
    new_amount DECIMAL(12,2),
    changed_by VARCHAR(100),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

DELIMITER //

CREATE TRIGGER after_transaction_insert
AFTER INSERT ON account_transaction
FOR EACH ROW
BEGIN
    INSERT INTO transaction_audit
    (
        transaction_id,
        account_id,
        operation_type,
        old_amount,
        new_amount,
        changed_by,
        changed_at
    )
    VALUES
    (
        NEW.transaction_id,
        NEW.account_id,
        'INSERT',
        NULL,
        NEW.amount,
        USER(),
        NOW()
    );
END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER after_transaction_update
AFTER UPDATE ON account_transaction
FOR EACH ROW
BEGIN
    INSERT INTO transaction_audit
    (
        transaction_id,
        account_id,
        operation_type,
        old_amount,
        new_amount,
        changed_by,
        changed_at
    )
    VALUES
    (
        NEW.transaction_id,
        NEW.account_id,
        'UPDATE',
        OLD.amount,
        NEW.amount,
        USER(),
        NOW()
    );
END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER after_transaction_delete
AFTER DELETE ON account_transaction
FOR EACH ROW
BEGIN
    INSERT INTO transaction_audit
    (
        transaction_id,
        account_id,
        operation_type,
        old_amount,
        new_amount,
        changed_by,
        changed_at
    )
    VALUES
    (
        OLD.transaction_id,
        OLD.account_id,
        'DELETE',
        OLD.amount,
        NULL,
        USER(),
        NOW()
    );
END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER before_account_update
BEFORE UPDATE ON accounts
FOR EACH ROW
BEGIN
    IF NEW.account_type = 'SAVINGS'
       AND NEW.balance < 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
        'Savings account balance cannot be negative';

    END IF;
END //

DELIMITER ;

INSERT INTO account_transaction
(account_id, transaction_type, amount)
VALUES
(1, 'DEPOSIT', 5000);
SELECT * FROM transaction_audit;

UPDATE account_transaction
SET amount = 7000
WHERE transaction_id = 1;
SELECT * FROM transaction_audit;

DELETE FROM account_transaction
WHERE transaction_id = 1;
SELECT * FROM transaction_audit;

UPDATE accounts
SET balance = -500
WHERE account_id = 1;
SELECT * FROM accounts
WHERE account_id = 1;

SELECT * FROM accounts;

UPDATE accounts
SET balance = CASE account_id
    WHEN 1 THEN 24000
    WHEN 2 THEN 13000
    WHEN 3 THEN 49000
    WHEN 4 THEN -1000
    WHEN 5 THEN 29500
END
WHERE account_id IN (1, 2, 3, 4, 5);

SELECT * FROM accounts;

SHOW TRIGGERS;