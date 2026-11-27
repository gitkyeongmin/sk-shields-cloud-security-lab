-- 2026-11-23 / 복구가 필요할 때만 DB 인스턴스의 MySQL root에서 실행한다.
-- 정상 적용 절차에서 자동 실행하지 않는다.
-- 팀원의 users 쓰기 작업과 Tomcat을 중단한 뒤,
-- 02-verify.sql의 건수/ID 집합 조회로 백업과 현재 사용자가 일치하는지 먼저 확인한다.
-- 백업이 없거나, ID가 달라졌거나, 마이그레이션 후 계정/비밀번호가 새로 변경됐다면
-- 자동 복원하지 말고 변경 범위를 먼저 검토한다.

START TRANSACTION;

-- user_id를 기준으로 비밀번호 값만 복원한다.
-- 사용자 행/ID, 역할, 이름, 이메일, projects/documents 외래키는 재생성하지 않는다.
UPDATE agency_db.users AS u
INNER JOIN diaglab_auth_backup.users_password_20261123 AS b
ON b.user_id = u.user_id
SET u.password = b.password;

SELECT ROW_COUNT() AS changed_password_rows;

-- UPDATE 오류가 발생했다면 COMMIT 대신 ROLLBACK을 실행한다.
-- 오류 없이 복원됐다면 아래 COMMIT을 실행한다.
COMMIT;

SELECT COUNT(*) AS restored_user_rows FROM agency_db.users;

-- DB 복원만으로 DB 해시 인증 Servlet이 평문을 인증할 수 있게 되는 것은 아니다.
-- README의 앱 소스/배포 class 복구 절차도 함께 수행한다.
