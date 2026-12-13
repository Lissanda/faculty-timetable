BEGIN;
-- Полный снимок edu. Запускать последовательно, при стабильном снимке
-- источника (REPEATABLE READ). Отсутствие связи означает её закрытие.
CREATE TABLE dv.batches (loaded_at timestamptz PRIMARY KEY);
CREATE FUNCTION dv.capture(ts timestamptz)
RETURNS void LANGUAGE plpgsql SET search_path = dv, pg_catalog AS $$
BEGIN
    LOCK TABLE h_faculty IN SHARE ROW EXCLUSIVE MODE;
    IF ts IS NULL OR EXISTS (SELECT FROM batches WHERE loaded_at >= ts) THEN
        RAISE EXCEPTION 'Нужна более поздняя дата загрузки';
    END IF;
    INSERT INTO batches VALUES (ts);

    -- Факультет. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_faculty(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.faculty ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_faculty(parent_id,loaded_at,src,title)
    SELECT h.id, ts, 'edu', b.title
    FROM edu.faculty b JOIN h_faculty h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_faculty WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.title)
          IS DISTINCT FROM ROW(old.title);

    -- Учебная группа. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_cohort(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.cohort ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_cohort(parent_id,loaded_at,src,admission_year)
    SELECT h.id, ts, 'edu', b.admission_year
    FROM edu.cohort b JOIN h_cohort h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_cohort WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.admission_year)
          IS DISTINCT FROM ROW(old.admission_year);

    -- Дисциплина. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_subject(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.subject ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_subject(parent_id,loaded_at,src,title)
    SELECT h.id, ts, 'edu', b.title
    FROM edu.subject b JOIN h_subject h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_subject WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.title)
          IS DISTINCT FROM ROW(old.title);

    -- Преподаватель. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_teacher(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.teacher ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_teacher(parent_id,loaded_at,src,full_name)
    SELECT h.id, ts, 'edu', b.full_name
    FROM edu.teacher b JOIN h_teacher h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_teacher WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.full_name)
          IS DISTINCT FROM ROW(old.full_name);

    -- Аудитория. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_room(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.room ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_room(parent_id,loaded_at,src,capacity)
    SELECT h.id, ts, 'edu', b.capacity
    FROM edu.room b JOIN h_room h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_room WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.capacity)
          IS DISTINCT FROM ROW(old.capacity);

    -- Занятие. Повторное чтение ключа не создаёт новый хаб.
    INSERT INTO h_lesson(code,loaded_at,src)
    SELECT code, ts, 'edu' FROM edu.lesson ON CONFLICT (code) DO NOTHING;
    INSERT INTO s_lesson(parent_id,loaded_at,src,day_on,slot,kind)
    SELECT h.id, ts, 'edu', b.day_on, b.slot, b.kind
    FROM edu.lesson b JOIN h_lesson h USING(code)
    LEFT JOIN LATERAL (
        SELECT * FROM s_lesson WHERE parent_id=h.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.parent_id IS NULL OR ROW(b.day_on, b.slot, b.kind)
          IS DISTINCT FROM ROW(old.day_on, old.slot, old.kind);

    -- Вставляем новые комбинации ключей до записи статусов.
    INSERT INTO l_membership(faculty_id, cohort_id, loaded_at, src)
    SELECT faculty.id AS faculty_id, cohort.id AS cohort_id, ts, 'edu'
    FROM edu.cohort b
        JOIN h_faculty faculty ON faculty.id IS NOT NULL AND faculty.code=b.faculty_code
        JOIN h_cohort cohort ON cohort.id IS NOT NULL AND cohort.code=b.code
    ON CONFLICT DO NOTHING;

    WITH snapshot AS (
        SELECT faculty.id AS faculty_id, cohort.id AS cohort_id
        FROM edu.cohort b
        JOIN h_faculty faculty ON faculty.id IS NOT NULL AND faculty.code=b.faculty_code
        JOIN h_cohort cohort ON cohort.id IS NOT NULL AND cohort.code=b.code
    )
    INSERT INTO s_membership(parent_id,loaded_at,src,active)
    SELECT a.id, ts, 'edu', b.faculty_id IS NOT NULL
    FROM l_membership a LEFT JOIN snapshot b USING (faculty_id, cohort_id)
    LEFT JOIN LATERAL (
        SELECT active FROM s_membership WHERE parent_id=a.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.active IS DISTINCT FROM (b.faculty_id IS NOT NULL);

    -- Вставляем новые комбинации ключей до записи статусов.
    INSERT INTO l_assignment(lesson_id, cohort_id, subject_id, teacher_id, room_id, loaded_at, src)
    SELECT lesson.id AS lesson_id, cohort.id AS cohort_id, subject.id AS subject_id, teacher.id AS teacher_id, room.id AS room_id, ts, 'edu'
    FROM edu.lesson b
        JOIN h_lesson lesson ON lesson.id IS NOT NULL AND lesson.code=b.code
        JOIN h_cohort cohort ON cohort.id IS NOT NULL AND cohort.code=b.cohort_code
        JOIN h_subject subject ON subject.id IS NOT NULL AND subject.code=b.subject_code
        JOIN h_teacher teacher ON teacher.id IS NOT NULL AND teacher.code=b.teacher_code
        JOIN h_room room ON room.id IS NOT NULL AND room.code=b.room_code
    ON CONFLICT DO NOTHING;

    WITH snapshot AS (
        SELECT lesson.id AS lesson_id, cohort.id AS cohort_id, subject.id AS subject_id, teacher.id AS teacher_id, room.id AS room_id
        FROM edu.lesson b
        JOIN h_lesson lesson ON lesson.id IS NOT NULL AND lesson.code=b.code
        JOIN h_cohort cohort ON cohort.id IS NOT NULL AND cohort.code=b.cohort_code
        JOIN h_subject subject ON subject.id IS NOT NULL AND subject.code=b.subject_code
        JOIN h_teacher teacher ON teacher.id IS NOT NULL AND teacher.code=b.teacher_code
        JOIN h_room room ON room.id IS NOT NULL AND room.code=b.room_code
    )
    INSERT INTO s_assignment(parent_id,loaded_at,src,active)
    SELECT a.id, ts, 'edu', b.lesson_id IS NOT NULL
    FROM l_assignment a LEFT JOIN snapshot b USING (lesson_id, cohort_id, subject_id, teacher_id, room_id)
    LEFT JOIN LATERAL (
        SELECT active FROM s_assignment WHERE parent_id=a.id
        ORDER BY loaded_at DESC LIMIT 1
    ) old ON true
    WHERE old.active IS DISTINCT FROM (b.lesson_id IS NOT NULL);
END;
$$;
COMMIT;
