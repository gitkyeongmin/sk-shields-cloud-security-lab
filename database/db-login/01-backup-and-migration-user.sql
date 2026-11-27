-- 2026-11-23 / DB 인스턴스의 MySQL root에서 문장을 순서대로 실행한다.
-- 모든 팀원의 users 쓰기 작업을 중단하고 WAS의 Tomcat도 중지한 상태여야 한다.
-- 오류가 발생하면 다음 문장을 실행하지 않는다. mysql --force는 사용하지 않는다.
-- 이 파일은 기존 사용자/외래키를 재생성하거나 삭제하지 않는다.

-- 1. 비밀번호 값을 출력하지 않고 현재 행 수를 확인한다.
SELECT COUNT(*) AS source_user_rows FROM agency_db.users;

-- 2. 앱 계정이 접근하지 않는 별도 스키마에 평문 비밀번호 복구본을 보관한다.
-- WasToDb 또는 다른 앱 계정에 이 스키마의 권한을 부여하지 않는다.
CREATE DATABASE IF NOT EXISTS diaglab_auth_backup;

-- IF NOT EXISTS를 붙이지 않는다. 동명 테이블이 있으면 중단하고 기존 복구본을 확인한다.
-- 기존 테이블을 DROP하거나 TRUNCATE해서 이름을 재사용하지 않는다.
CREATE TABLE diaglab_auth_backup.users_password_20261123 AS
SELECT user_id, password FROM agency_db.users;

SELECT
    (SELECT COUNT(*) FROM agency_db.users) AS source_user_rows,
    (SELECT COUNT(*) FROM diaglab_auth_backup.users_password_20261123) AS backup_user_rows;

-- 두 건수가 일치하는지 확인한 뒤에만 다음으로 진행한다.
-- 아래 비밀번호 자리표시자는 실행 전에 사용자가 정한 임시 강한 비밀번호로 교체한다.
-- 입력한 비밀번호는 채팅/스크린샷/발표자료에 올리지 않는다.
-- CREATE USER에도 IF NOT EXISTS를 붙이지 않는다. 기존 동명 계정이 있으면 확인 후 중단한다.
CREATE USER 'diaglab_migrate'@'10.0.31.203'
IDENTIFIED BY 'REPLACE_WITH_YOUR_TEMPORARY_STRONG_PASSWORD'
REQUIRE SSL;

-- 마이그레이션에 필요한 열 권한만 부여한다. WasToDb 권한은 변경하지 않는다.
GRANT SELECT (user_id, password), UPDATE (password)
ON agency_db.users TO 'diaglab_migrate'@'10.0.31.203';

-- 비밀번호/인증 해시를 조회하지 않고 권한과 TLS 요구만 확인한다.
SHOW GRANTS FOR 'diaglab_migrate'@'10.0.31.203';
SELECT User, Host, ssl_type
FROM mysql.user
WHERE User = 'diaglab_migrate' AND Host = '10.0.31.203';

-- ssl_type=ANY는 해당 계정에 암호화 연결을 요구한다는 뜻이다.
-- 임시 계정이 모든 IP에서 접근 가능하다는 뜻이 아니다.
