-- Day 7 | Set 2 - Bank Loan Portfolio
CREATE DATABASE IF NOT EXISTS Day_7;
USE Day_7;

DROP TABLE IF EXISTS guarantors, repayments, loans, bank_customers, branches;

CREATE TABLE branches (branch_id INT PRIMARY KEY, branch_name VARCHAR(50) NOT NULL);
CREATE TABLE bank_customers (customer_id INT PRIMARY KEY, customer_name VARCHAR(50) NOT NULL);
CREATE TABLE loans (
    loan_id INT PRIMARY KEY, customer_id INT NOT NULL, branch_id INT NOT NULL,
    loan_amount DECIMAL(12,2) NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES bank_customers(customer_id),
    FOREIGN KEY (branch_id) REFERENCES branches(branch_id)
);
-- One row per instalment. paid_date NULL = not paid.
CREATE TABLE repayments (
    repayment_id INT PRIMARY KEY AUTO_INCREMENT, loan_id INT NOT NULL,
    due_date DATE NOT NULL, paid_date DATE, amount DECIMAL(12,2) NOT NULL,
    FOREIGN KEY (loan_id) REFERENCES loans(loan_id)
);
CREATE TABLE guarantors (
    loan_id INT NOT NULL, customer_id INT NOT NULL,
    PRIMARY KEY (loan_id, customer_id),
    FOREIGN KEY (loan_id) REFERENCES loans(loan_id),
    FOREIGN KEY (customer_id) REFERENCES bank_customers(customer_id)
);

INSERT INTO branches VALUES (1,'Salem Main'),(2,'Chennai Central'),(3,'Coimbatore'),(4,'Madurai');
INSERT INTO bank_customers VALUES (1,'Kishore'),(2,'Arun'),(3,'Priya'),(4,'Rahul'),(5,'Divya'),(6,'Manoj');
INSERT INTO loans VALUES
(1,1,1,500000),(2,1,2,200000),(3,2,1,150000),(4,3,2,900000),(5,4,3,300000),(6,5,3,800000),(7,5,1,100000);
INSERT INTO repayments (loan_id, due_date, paid_date, amount) VALUES
(1,'2026-10-05','2026-10-05',10000),(1,'2026-11-05','2026-11-04',10000),(1,'2026-12-05','2026-12-05',10000),
(2,'2026-08-10',NULL,5000),(2,'2026-09-10',NULL,5000),(2,'2026-10-10',NULL,5000),(2,'2026-11-10',NULL,5000),(2,'2026-12-10',NULL,5000),
(3,'2026-09-15','2026-09-15',4000),(3,'2026-10-15',NULL,4000),(3,'2026-11-15',NULL,4000),
(4,'2026-11-01','2026-11-01',20000),(4,'2026-12-01','2026-12-01',20000),
(5,'2026-07-20',NULL,8000),(5,'2026-08-20',NULL,8000),(5,'2026-09-20',NULL,8000),(5,'2026-10-20',NULL,8000),
(6,'2026-12-12','2026-12-12',18000);
INSERT INTO guarantors VALUES (1,2),(1,6),(3,1),(4,6),(6,3),(5,2);

SET @today = '2026-12-28';

-- Q1. Loans overdue by more than three instalments
SELECT l.loan_id, c.customer_name, COUNT(*) AS overdue_instalments, SUM(r.amount) AS overdue_amount
FROM loans l
INNER JOIN bank_customers c ON c.customer_id = l.customer_id
INNER JOIN repayments r ON r.loan_id = l.loan_id
WHERE r.paid_date IS NULL AND r.due_date < @today
GROUP BY l.loan_id, c.customer_name
HAVING COUNT(*) > 3;

-- Q2. Customers with loans in more than one branch
SELECT c.customer_name, COUNT(DISTINCT l.branch_id) AS branch_count
FROM bank_customers c INNER JOIN loans l ON l.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(DISTINCT l.branch_id) > 1;

-- Q3. Guarantors who are also borrowers (the loans table joined as "own loan")
SELECT DISTINCT c.customer_name AS guarantor_who_borrows
FROM guarantors g
INNER JOIN loans own ON own.customer_id = g.customer_id
INNER JOIN bank_customers c ON c.customer_id = g.customer_id;

-- Q3b. SELF JOIN on guarantors: two different guarantors of the same loan
SELECT a.loan_id, a.customer_id AS guarantor_1, b.customer_id AS guarantor_2
FROM guarantors a INNER JOIN guarantors b ON a.loan_id = b.loan_id AND a.customer_id < b.customer_id;

-- Q4. Branches with no loans
SELECT b.branch_name FROM branches b
LEFT JOIN loans l ON l.branch_id = b.branch_id
WHERE l.loan_id IS NULL;

-- Q5. Loan count and value per branch (all branches)
SELECT b.branch_name, COUNT(l.loan_id) AS loans, IFNULL(SUM(l.loan_amount), 0) AS portfolio
FROM branches b LEFT JOIN loans l ON l.branch_id = b.branch_id
GROUP BY b.branch_id, b.branch_name;

-- Q6. Customers without any loan
SELECT c.customer_name FROM bank_customers c
LEFT JOIN loans l ON l.customer_id = c.customer_id
WHERE l.loan_id IS NULL;

-- Q7. Guarantor and borrower name for each guarantee (customers table used twice)
SELECT g.loan_id, br.customer_name AS borrower, gu.customer_name AS guarantor
FROM guarantors g
INNER JOIN loans l ON l.loan_id = g.loan_id
INNER JOIN bank_customers br ON br.customer_id = l.customer_id
INNER JOIN bank_customers gu ON gu.customer_id = g.customer_id
ORDER BY g.loan_id;

-- Q8. Loans without a guarantor
SELECT l.loan_id, l.loan_amount FROM loans l
LEFT JOIN guarantors g ON g.loan_id = l.loan_id
WHERE g.loan_id IS NULL;

-- Q9. Customers whose total exposure exceeds their branch's average loan (CORRELATED subquery)
SELECT c.customer_name, b.branch_name, SUM(l.loan_amount) AS exposure_in_branch
FROM loans l
INNER JOIN bank_customers c ON c.customer_id = l.customer_id
INNER JOIN branches b ON b.branch_id = l.branch_id
GROUP BY c.customer_id, c.customer_name, l.branch_id, b.branch_name
HAVING SUM(l.loan_amount) > (SELECT AVG(x.loan_amount) FROM loans x WHERE x.branch_id = l.branch_id);

-- Q9b. UNCORRELATED version: total exposure above the bank-wide average loan
SELECT customer_id, SUM(loan_amount) AS total_exposure FROM loans
GROUP BY customer_id
HAVING SUM(loan_amount) > (SELECT AVG(loan_amount) FROM loans);

-- Q10. Customers with a loan but no repayment in the last 60 days (EXISTS / NOT EXISTS)
SELECT c.customer_name FROM bank_customers c
WHERE EXISTS (SELECT 1 FROM loans l WHERE l.customer_id = c.customer_id)
  AND NOT EXISTS (SELECT 1 FROM loans l INNER JOIN repayments r ON r.loan_id = l.loan_id
                  WHERE l.customer_id = c.customer_id
                    AND r.paid_date BETWEEN DATE_SUB(@today, INTERVAL 60 DAY) AND @today);

-- Nested subquery: branches whose highest loan is above the average of all branch maximums
SELECT b.branch_name, MAX(l.loan_amount) AS highest_loan
FROM loans l INNER JOIN branches b ON b.branch_id = l.branch_id
GROUP BY b.branch_id, b.branch_name
HAVING MAX(l.loan_amount) > (
    SELECT AVG(m.max_loan)
    FROM (SELECT MAX(loan_amount) AS max_loan FROM loans GROUP BY branch_id) m);

/* JUSTIFICATION NOTE
INNER JOIN  (Q1, Q2, Q3, Q7)  : only matching rows are meaningful.
LEFT JOIN   (Q4, Q5, Q6, Q8)  : the question is about rows that may have no match.
SELF JOIN   (Q3b)             : compares two rows of the same table.
Correlated subquery (Q9)      : the average depends on the branch of the outer row.
Uncorrelated subquery (Q9b)   : one bank-wide value, evaluated once.
EXISTS / NOT EXISTS (Q10)     : tests presence only, stops at the first match and is NULL-safe.
Nested subquery               : inner level finds each branch maximum, outer level averages them.
*/
