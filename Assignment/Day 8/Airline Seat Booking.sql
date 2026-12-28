-- Day 8 | Set 2 - Airline Seat Booking
CREATE DATABASE IF NOT EXISTS Day_8;
USE Day_8;

DROP TABLE IF EXISTS bookings, seats, passengers, flights;
DROP PROCEDURE IF EXISTS sp_book_seat;

CREATE TABLE flights (flight_id INT PRIMARY KEY, flight_no VARCHAR(10) NOT NULL);
CREATE TABLE passengers (passenger_id INT PRIMARY KEY, passenger_name VARCHAR(50) NOT NULL);
CREATE TABLE seats (
    flight_id INT NOT NULL, seat_no VARCHAR(4) NOT NULL,
    status ENUM('AVAILABLE','BOOKED') NOT NULL DEFAULT 'AVAILABLE',
    PRIMARY KEY (flight_id, seat_no), FOREIGN KEY (flight_id) REFERENCES flights(flight_id)
) ENGINE=InnoDB;
CREATE TABLE bookings (
    booking_id INT PRIMARY KEY AUTO_INCREMENT, flight_id INT NOT NULL, seat_no VARCHAR(4) NOT NULL,
    passenger_id INT NOT NULL, fare DECIMAL(10,2) NOT NULL, booking_date DATE NOT NULL,
    UNIQUE (flight_id, seat_no),
    FOREIGN KEY (flight_id, seat_no) REFERENCES seats(flight_id, seat_no),
    FOREIGN KEY (passenger_id) REFERENCES passengers(passenger_id)
) ENGINE=InnoDB;

INSERT INTO flights VALUES (1,'AI-501'),(2,'6E-202');
INSERT INTO passengers VALUES (1,'Kishore'),(2,'Arun'),(3,'Priya'),(4,'Rahul'),(5,'Divya'),(6,'Manoj'),(7,'Sneha');
INSERT INTO seats (flight_id, seat_no) VALUES
(1,'1A'),(1,'1B'),(1,'1C'),(1,'2A'),(1,'2B'),(2,'1A'),(2,'1B'),(2,'1C'),(2,'2A');

-- Task 1: booking transaction with SELECT ... FOR UPDATE
DELIMITER //
CREATE PROCEDURE sp_book_seat(IN p_flight INT, IN p_seat VARCHAR(4), IN p_passenger INT, IN p_fare DECIMAL(10,2))
BEGIN
    DECLARE v_status VARCHAR(10) DEFAULT NULL;
    DECLARE v_msg TEXT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
        ROLLBACK;
        SELECT CONCAT('REJECTED: ', v_msg) AS result;
    END;
    START TRANSACTION;
    SELECT status INTO v_status FROM seats WHERE flight_id = p_flight AND seat_no = p_seat FOR UPDATE;
    IF v_status IS NULL OR v_status <> 'AVAILABLE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Seat is not available';
    END IF;
    INSERT INTO bookings (flight_id, seat_no, passenger_id, fare, booking_date)
    VALUES (p_flight, p_seat, p_passenger, p_fare, CURDATE());
    UPDATE seats SET status = 'BOOKED' WHERE flight_id = p_flight AND seat_no = p_seat;
    COMMIT;
    SELECT 'BOOKED' AS result;
END //
DELIMITER ;

CALL sp_book_seat(1,'1A',1,6500);
CALL sp_book_seat(1,'1B',2,5200);
CALL sp_book_seat(1,'1C',3,5200);   -- same fare as 1B (tie)
CALL sp_book_seat(1,'2A',4,4100);
CALL sp_book_seat(2,'1A',5,3900);
CALL sp_book_seat(2,'1B',6,3900);
CALL sp_book_seat(2,'1C',7,3000);
CALL sp_book_seat(1,'1A',7,7000);   -- already booked: rejected
SELECT * FROM bookings;

/* Task 2: TWO SESSIONS BOOKING THE SAME SEAT (flight 1, seat 2B)
   Session A: START TRANSACTION;
              SELECT status FROM seats WHERE flight_id=1 AND seat_no='2B' FOR UPDATE;
   Session B: CALL sp_book_seat(1,'2B',6,4500);     -- WAITS: A holds the row lock
   Session A: INSERT INTO bookings (flight_id,seat_no,passenger_id,fare,booking_date)
                  VALUES (1,'2B',5,4500,CURDATE());
              UPDATE seats SET status='BOOKED' WHERE flight_id=1 AND seat_no='2B';
              COMMIT;                                -- B wakes up, reads BOOKED, is rejected

   LOCKING NOTE
   FOR UPDATE puts an exclusive lock on the seat row until COMMIT/ROLLBACK. A second locking read
   on that row waits (up to innodb_lock_wait_timeout, 50 s by default) and then reads the latest
   committed value, so the seat cannot be sold twice. The UNIQUE key on bookings is a second guard.
   Real timings are in the Output folder.
*/

-- Task 3: RANK and DENSE_RANK by fare per flight
-- Tied fares share a rank. RANK then skips numbers (1,2,2,4); DENSE_RANK does not (1,2,2,3).
SELECT f.flight_no, p.passenger_name, b.fare,
       RANK()       OVER (PARTITION BY b.flight_id ORDER BY b.fare DESC) AS fare_rank,
       DENSE_RANK() OVER (PARTITION BY b.flight_id ORDER BY b.fare DESC) AS fare_dense_rank
FROM bookings b
JOIN flights f ON f.flight_id = b.flight_id
JOIN passengers p ON p.passenger_id = b.passenger_id;

-- Task 4: CTE version with running revenue per flight
WITH report AS (
    SELECT b.booking_id, b.flight_id, f.flight_no, p.passenger_name, b.fare
    FROM bookings b
    JOIN flights f ON f.flight_id = b.flight_id
    JOIN passengers p ON p.passenger_id = b.passenger_id
)
SELECT flight_no, booking_id, passenger_name, fare,
       RANK()       OVER (PARTITION BY flight_id ORDER BY fare DESC) AS fare_rank,
       DENSE_RANK() OVER (PARTITION BY flight_id ORDER BY fare DESC) AS fare_dense_rank,
       SUM(fare)    OVER (PARTITION BY flight_id ORDER BY booking_id) AS running_revenue
FROM report
ORDER BY flight_no, booking_id;

-- Task 5: passengers paying above their flight's average (correlated subquery)
SELECT f.flight_no, p.passenger_name, b.fare
FROM bookings b
JOIN flights f ON f.flight_id = b.flight_id
JOIN passengers p ON p.passenger_id = b.passenger_id
WHERE b.fare > (SELECT AVG(x.fare) FROM bookings x WHERE x.flight_id = b.flight_id);
