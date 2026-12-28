CREATE TABLE wards (
    ward_id INT PRIMARY KEY AUTO_INCREMENT,
    ward_name VARCHAR(100) NOT NULL,
    capacity INT NOT NULL,
    occupied_beds INT DEFAULT 0,

    CHECK (capacity > 0),
    CHECK (occupied_beds >= 0),
    CHECK (occupied_beds <= capacity)
);
INSERT INTO wards
(ward_name, capacity, occupied_beds)
VALUES
('General Ward', 10, 5),
('ICU', 5, 3),
('Emergency Ward', 8, 7),
('Pediatric Ward', 6, 2),
('Maternity Ward', 4, 4);

CREATE TABLE admissions (
    admission_id INT PRIMARY KEY AUTO_INCREMENT,
    patient_name VARCHAR(100) NOT NULL,
    ward_id INT NOT NULL,
    admission_date DATE NOT NULL,
    discharge_date DATE DEFAULT NULL,
    admission_status ENUM('ADMITTED', 'DISCHARGED')
    DEFAULT 'ADMITTED',

    FOREIGN KEY (ward_id)
    REFERENCES wards(ward_id)
);
INSERT INTO admissions
(patient_name, ward_id, admission_date)
VALUES
('Patient A', 1, '2026-12-15'),
('Patient B', 1, '2026-12-15'),
('Patient C', 1, '2026-12-16'),
('Patient D', 1, '2026-12-17'),
('Patient E', 1, '2026-12-18'),

('Patient F', 2, '2026-12-15'),
('Patient G', 2, '2026-12-16'),
('Patient H', 2, '2026-12-17'),

('Patient I', 3, '2026-12-15'),
('Patient J', 3, '2026-12-16'),
('Patient K', 3, '2026-12-17'),
('Patient L', 3, '2026-12-18'),
('Patient M', 3, '2026-12-19'),
('Patient N', 3, '2026-12-20'),
('Patient O', 3, '2026-12-21'),

('Patient P', 4, '2026-12-15'),
('Patient Q', 4, '2026-12-16'),

('Patient R', 5, '2026-12-15'),
('Patient S', 5, '2026-12-16'),
('Patient T', 5, '2026-12-17'),
('Patient U', 5, '2026-12-18');

CREATE TABLE admission_audit (
    audit_id INT PRIMARY KEY AUTO_INCREMENT,
    admission_id INT,
    patient_name VARCHAR(100),
    ward_id INT,
    operation_type VARCHAR(20),
    old_status VARCHAR(20),
    new_status VARCHAR(20),
    changed_by VARCHAR(100),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

SELECT * FROM wards;
SELECT * FROM admissions;
SELECT * FROM admission_audit;

DELIMITER //

CREATE TRIGGER before_insert_admission
BEFORE INSERT ON admissions
FOR EACH ROW
BEGIN
    DECLARE total_capacity INT;
    DECLARE occupied INT;

    SELECT capacity, occupied_beds
    INTO total_capacity, occupied
    FROM wards
    WHERE ward_id = NEW.ward_id;

    IF occupied >= total_capacity THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ward capacity is full. Admission rejected!';
    END IF;
END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER after_insert_admission
AFTER INSERT ON admissions
FOR EACH ROW
BEGIN
    IF NEW.admission_status = 'ADMITTED' THEN

        UPDATE wards
        SET occupied_beds = occupied_beds + 1
        WHERE ward_id = NEW.ward_id;

    END IF;

    INSERT INTO admission_audit
    (
        admission_id,
        patient_name,
        ward_id,
        operation_type,
        old_status,
        new_status,
        changed_by,
        changed_at
    )
    VALUES
    (
        NEW.admission_id,
        NEW.patient_name,
        NEW.ward_id,
        'INSERT',
        NULL,
        NEW.admission_status,
        USER(),
        NOW()
    );
END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER after_update_admission
AFTER UPDATE ON admissions
FOR EACH ROW
BEGIN

    IF OLD.admission_status = 'ADMITTED'
       AND NEW.admission_status = 'DISCHARGED' THEN

        UPDATE wards
        SET occupied_beds = occupied_beds - 1
        WHERE ward_id = OLD.ward_id;

    ELSEIF OLD.admission_status = 'DISCHARGED'
       AND NEW.admission_status = 'ADMITTED' THEN

        UPDATE wards
        SET occupied_beds = occupied_beds + 1
        WHERE ward_id = NEW.ward_id;

    ELSEIF OLD.ward_id <> NEW.ward_id THEN

        IF NEW.admission_status = 'ADMITTED' THEN
            UPDATE wards
            SET occupied_beds = occupied_beds - 1
            WHERE ward_id = OLD.ward_id;

            UPDATE wards
            SET occupied_beds = occupied_beds + 1
            WHERE ward_id = NEW.ward_id;
        END IF;

    END IF;

    INSERT INTO admission_audit
    (
        admission_id,
        patient_name,
        ward_id,
        operation_type,
        old_status,
        new_status,
        changed_by,
        changed_at
    )
    VALUES
    (
        NEW.admission_id,
        NEW.patient_name,
        NEW.ward_id,
        'UPDATE',
        OLD.admission_status,
        NEW.admission_status,
        USER(),
        NOW()
    );

END //

DELIMITER ;

DELIMITER //

CREATE TRIGGER after_delete_admission
AFTER DELETE ON admissions
FOR EACH ROW
BEGIN

    IF OLD.admission_status = 'ADMITTED' THEN

        UPDATE wards
        SET occupied_beds = occupied_beds - 1
        WHERE ward_id = OLD.ward_id;

    END IF;

    INSERT INTO admission_audit
    (
        admission_id,
        patient_name,
        ward_id,
        operation_type,
        old_status,
        new_status,
        changed_by,
        changed_at
    )
    VALUES
    (
        OLD.admission_id,
        OLD.patient_name,
        OLD.ward_id,
        'DELETE',
        OLD.admission_status,
        NULL,
        USER(),
        NOW()
    );

END //

DELIMITER ;

INSERT INTO admissions
(patient_name, ward_id, admission_date)
VALUES
('Patient V', 1, CURDATE());

SELECT * FROM wards
WHERE ward_id = 1;
SELECT * FROM admission_audit;

INSERT INTO admissions
(patient_name, ward_id, admission_date)
VALUES
('Patient W', 5, CURDATE());
SELECT * FROM wards
WHERE ward_id = 5;

UPDATE admissions
SET admission_status = 'DISCHARGED',
    discharge_date = CURDATE()
WHERE admission_id = 1;
SELECT * FROM wards
WHERE ward_id = 1;

SELECT * FROM admission_audit;

DELETE FROM admissions
WHERE admission_id = 2;
SELECT * FROM wards
WHERE ward_id = 1;

SELECT * FROM admission_audit;

INSERT INTO admissions
(patient_name, ward_id, admission_date)
VALUES
('Patient X', 2, CURDATE()),
('Patient Y', 2, CURDATE()),
('Patient Z', 2, CURDATE());

SELECT * FROM wards
WHERE ward_id = 2;

SELECT * FROM admissions
WHERE ward_id = 2;

SELECT * FROM admission_audit
WHERE ward_id = 2;