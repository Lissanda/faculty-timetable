-- Учебные данные. После проверки изменения отменяются.
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL TIME ZONE 'UTC';
INSERT INTO edu.faculty VALUES ('FIT','Факультет информационных технологий');
INSERT INTO edu.cohort VALUES ('231-363',2023,'FIT'), ('231-364',2023,'FIT');
INSERT INTO edu.subject VALUES ('DW','Хранилища данных'), ('DB','Базы данных');
INSERT INTO edu.teacher VALUES ('T1','Иванов И. И.'), ('T2','Петрова А. А.');
INSERT INTO edu.room VALUES ('A-301',30), ('A-305',32);
INSERT INTO edu.lesson VALUES
 ('L01','2026-09-14',2,'лекция','231-363','DW','T1','A-301'),
 ('L02','2026-09-14',2,'практика','231-364','DB','T2','A-305');

-- При каждом переносе конфликтует ровно один ресурс.
DO $$
BEGIN
 BEGIN
  UPDATE edu.lesson SET cohort_code='231-363' WHERE code='L02';
  RAISE EXCEPTION 'Группа занята';
 EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK: группа'; END;
 BEGIN
  UPDATE edu.lesson SET teacher_code='T1' WHERE code='L02';
  RAISE EXCEPTION 'Преподаватель занят';
 EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK: преподаватель'; END;
 BEGIN
  UPDATE edu.lesson SET room_code='A-301' WHERE code='L02';
  RAISE EXCEPTION 'Аудитория занята';
 EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK: аудитория'; END;
 BEGIN
  UPDATE edu.lesson SET slot=9 WHERE code='L02';
  RAISE EXCEPTION 'Недопустимая пара';
 EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK: номер пары'; END;
 BEGIN
  UPDATE edu.lesson SET subject_code='NONE' WHERE code='L02';
  RAISE EXCEPTION 'Неизвестная дисциплина';
 EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK: внешний ключ'; END;
END $$;
SELECT dv.capture('2026-09-10 09:00+00');
-- Перенос одновременно меняет описание занятия и связь с аудиторией.
UPDATE edu.lesson SET slot=3, room_code='A-305' WHERE code='L01';
SELECT dv.capture('2026-09-11 09:00+00');
SELECT dv.capture('2026-09-12 09:00+00');

DO $$
BEGIN
 IF (SELECT count(*) FROM dv.s_lesson)<>3
 OR (SELECT count(*) FROM dv.s_assignment)<>4
 OR (SELECT count(*) FROM dv.l_assignment)<>3
 OR (SELECT count(*) FROM dv.s_membership)<>2
 OR (SELECT count(*) FROM dv.current_schedule)<>2
 OR EXISTS (SELECT code,cohort_code,day_on,slot,kind,subject_code,
                   teacher_code,room_code FROM edu.lesson
            EXCEPT ALL SELECT * FROM dv.current_schedule)
 THEN RAISE EXCEPTION 'Ошибка сверки'; END IF;
 RAISE NOTICE 'OK: история, повторная загрузка и текущее расписание';
END $$;
-- Восстановление аудитории и пары на момент каждого снимка.
SELECT b.loaded_at, h.code, d.slot, r.code AS room
FROM dv.batches b CROSS JOIN dv.h_lesson h
JOIN dv.l_assignment a ON a.lesson_id=h.id
JOIN dv.h_room r ON r.id=a.room_id
JOIN LATERAL (
 SELECT slot FROM dv.s_lesson
 WHERE parent_id=h.id AND loaded_at<=b.loaded_at
 ORDER BY loaded_at DESC LIMIT 1
) d ON true
JOIN LATERAL (
 SELECT active FROM dv.s_assignment
 WHERE parent_id=a.id AND loaded_at<=b.loaded_at
 ORDER BY loaded_at DESC LIMIT 1
) x ON x.active
WHERE h.code='L01' ORDER BY b.loaded_at;
SELECT * FROM edu.schedule ORDER BY code;
SELECT * FROM dv.current_schedule ORDER BY code;
ROLLBACK;
