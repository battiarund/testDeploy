SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS class_schedule (
    id INT AUTO_INCREMENT PRIMARY KEY,
    section VARCHAR(10) NOT NULL,
    course_code VARCHAR(20) NOT NULL,
    course_name VARCHAR(120) NOT NULL,
    class_day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    classroom VARCHAR(64) NOT NULL,
    instructor VARCHAR(120) NOT NULL,
    UNIQUE KEY uq_class_schedule_course_section (course_code, section),
    CHECK (end_time > start_time)
) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

INSERT INTO class_schedule
    (section, course_code, course_name, class_day, start_time, end_time, classroom, instructor)
VALUES
    ('01', 'INT101', 'พื้นฐานการพัฒนาเว็บ', 'จันทร์', '09:00:00', '12:00:00', 'อาคาร A ห้อง 201', 'อ.กมลพร (ข้อมูลจำลอง)'),
    ('02', 'DB202', 'ระบบฐานข้อมูล', 'อังคาร', '13:00:00', '16:00:00', 'อาคาร C ห้อง 305', 'อ.ธนา (ข้อมูลจำลอง)'),
    ('01', 'INT504', 'การติดตั้งระบบ', 'พุธ', '09:00:00', '12:00:00', 'อาคาร A ห้อง 401', 'อ.ปรีชา (ข้อมูลจำลอง)'),
    ('03', 'NET203', 'เครือข่ายคอมพิวเตอร์', 'พฤหัสบดี', '13:00:00', '16:00:00', 'อาคาร B ห้อง 109', 'อ.วรรณา (ข้อมูลจำลอง)'),
    ('01', 'SEC101', 'ความมั่นคงปลอดภัยสารสนเทศ', 'ศุกร์', '09:00:00', '12:00:00', 'อาคาร C ห้อง 202', 'อ.มนัส (ข้อมูลจำลอง)')
ON DUPLICATE KEY UPDATE
    course_name = VALUES(course_name),
    class_day = VALUES(class_day),
    start_time = VALUES(start_time),
    end_time = VALUES(end_time),
    classroom = VALUES(classroom),
    instructor = VALUES(instructor);
