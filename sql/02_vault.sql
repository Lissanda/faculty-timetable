-- Хранилище истории. Все отметки времени относятся к загрузке.
BEGIN;
CREATE SCHEMA dv;
SET LOCAL search_path = dv, pg_catalog;

-- Факультет. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_faculty (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Учебная группа. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_cohort (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Дисциплина. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_subject (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Преподаватель. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_teacher (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Аудитория. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_room (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Занятие. В хабе хранится только устойчивый бизнес-ключ и метаданные.
CREATE TABLE h_lesson (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    src text NOT NULL
);

-- Принадлежность группы факультету.
CREATE TABLE l_membership (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    faculty_id bigint NOT NULL REFERENCES h_faculty(id),
    cohort_id bigint NOT NULL REFERENCES h_cohort(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    UNIQUE (faculty_id, cohort_id)
);

-- Состав участников и место занятия.
CREATE TABLE l_assignment (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lesson_id bigint NOT NULL REFERENCES h_lesson(id),
    cohort_id bigint NOT NULL REFERENCES h_cohort(id),
    subject_id bigint NOT NULL REFERENCES h_subject(id),
    teacher_id bigint NOT NULL REFERENCES h_teacher(id),
    room_id bigint NOT NULL REFERENCES h_room(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    UNIQUE (lesson_id, cohort_id, subject_id, teacher_id, room_id)
);

-- Версии описания объекта.
CREATE TABLE s_faculty (
    parent_id bigint NOT NULL REFERENCES h_faculty(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    title text NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Версии описания объекта.
CREATE TABLE s_cohort (
    parent_id bigint NOT NULL REFERENCES h_cohort(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    admission_year int NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Версии описания объекта.
CREATE TABLE s_subject (
    parent_id bigint NOT NULL REFERENCES h_subject(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    title text NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Версии описания объекта.
CREATE TABLE s_teacher (
    parent_id bigint NOT NULL REFERENCES h_teacher(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    full_name text NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Версии описания объекта.
CREATE TABLE s_room (
    parent_id bigint NOT NULL REFERENCES h_room(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    capacity int NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Версии описания объекта.
CREATE TABLE s_lesson (
    parent_id bigint NOT NULL REFERENCES h_lesson(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    day_on date NOT NULL,
    slot int NOT NULL,
    kind text NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Признак действия связи на момент загрузки.
CREATE TABLE s_membership (
    parent_id bigint NOT NULL REFERENCES l_membership(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    active boolean NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Признак действия связи на момент загрузки.
CREATE TABLE s_assignment (
    parent_id bigint NOT NULL REFERENCES l_assignment(id),
    loaded_at timestamptz NOT NULL,
    src text NOT NULL,
    active boolean NOT NULL,
    PRIMARY KEY (parent_id, loaded_at)
);

-- Сначала выбираем последнюю версию каждой связи, затем проверяем active.
CREATE VIEW current_schedule AS
WITH state AS (
    SELECT DISTINCT ON (parent_id) parent_id, active
    FROM s_assignment ORDER BY parent_id, loaded_at DESC
), detail AS (
    SELECT DISTINCT ON (parent_id) *
    FROM s_lesson ORDER BY parent_id, loaded_at DESC
)
SELECT h.code, c.code AS cohort_code, d.day_on, d.slot, d.kind,
       s.code AS subject_code, t.code AS teacher_code, r.code AS room_code
FROM l_assignment a
JOIN state x ON x.parent_id=a.id AND x.active
JOIN h_lesson h ON h.id=a.lesson_id
JOIN detail d ON d.parent_id=h.id
JOIN h_cohort c ON c.id=a.cohort_id
JOIN h_subject s ON s.id=a.subject_id
JOIN h_teacher t ON t.id=a.teacher_id
JOIN h_room r ON r.id=a.room_id;
COMMIT;
