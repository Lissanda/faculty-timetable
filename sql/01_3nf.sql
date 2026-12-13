-- Текущее расписание. Коды выдаёт учебная система.
BEGIN;
CREATE SCHEMA edu;
SET LOCAL search_path = edu, pg_catalog;

-- Факультет. Код сохраняется при изменении атрибутов.
CREATE TABLE faculty (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    title text NOT NULL
);

-- Учебная группа. Код сохраняется при изменении атрибутов.
CREATE TABLE cohort (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    admission_year int NOT NULL CHECK (admission_year BETWEEN 1900 AND 2200),
    faculty_code text NOT NULL REFERENCES faculty(code)
);

-- Дисциплина. Код сохраняется при изменении атрибутов.
CREATE TABLE subject (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    title text NOT NULL
);

-- Преподаватель. Код сохраняется при изменении атрибутов.
CREATE TABLE teacher (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    full_name text NOT NULL
);

-- Аудитория. Код сохраняется при изменении атрибутов.
CREATE TABLE room (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    capacity int NOT NULL CHECK (capacity > 0)
);

-- Занятие. Код сохраняется при изменении атрибутов.
CREATE TABLE lesson (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    day_on date NOT NULL,
    slot int NOT NULL CHECK (slot BETWEEN 1 AND 8),
    kind text NOT NULL CHECK (kind IN ('лекция','практика','лабораторная')),
    cohort_code text NOT NULL REFERENCES cohort(code),
    subject_code text NOT NULL REFERENCES subject(code),
    teacher_code text NOT NULL REFERENCES teacher(code),
    room_code text NOT NULL REFERENCES room(code),
    -- Одна группа, преподаватель и аудитория заняты только раз за пару.
    UNIQUE (cohort_code, day_on, slot),
    UNIQUE (teacher_code, day_on, slot),
    UNIQUE (room_code, day_on, slot)
);

-- Вывод расписания для деканата без повторного хранения названий.
CREATE VIEW schedule AS
SELECT l.code, f.title AS faculty, c.code AS cohort, l.day_on,
       l.slot, s.title AS subject, l.kind, t.full_name, l.room_code
FROM lesson l
JOIN cohort c ON c.code=l.cohort_code
JOIN faculty f ON f.code=c.faculty_code
JOIN subject s ON s.code=l.subject_code
JOIN teacher t ON t.code=l.teacher_code;

COMMENT ON COLUMN lesson.slot IS 'Номер пары по общей сетке факультета';
COMMENT ON COLUMN lesson.code IS 'Постоянный номер занятия, включая переносы';
COMMIT;
