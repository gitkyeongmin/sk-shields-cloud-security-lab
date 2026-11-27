-- 2026-11-23 / DB 인스턴스의 MySQL root에서 확인한다.
-- 비밀번호 원문/해시는 출력하지 않는다.

-- 1. 사용자 수와 백업 수가 같은지 확인한다.
SELECT
    (SELECT COUNT(*) FROM agency_db.users) AS current_user_rows,
    (SELECT COUNT(*) FROM diaglab_auth_backup.users_password_20261123) AS backup_user_rows;

-- 2. 마이그레이션 전후 사용자 ID 집합이 유지됐는지 확인한다. 두 값 모두 0이어야 한다.
SELECT COUNT(*) AS backup_ids_missing_from_users
FROM diaglab_auth_backup.users_password_20261123 AS b
LEFT JOIN agency_db.users AS u ON u.user_id = b.user_id
WHERE u.user_id IS NULL;

SELECT COUNT(*) AS user_ids_missing_from_backup
FROM agency_db.users AS u
LEFT JOIN diaglab_auth_backup.users_password_20261123 AS b ON b.user_id = u.user_id
WHERE b.user_id IS NULL;

-- 3. 저장 형식의 간단한 집계다. 이 SQL만으로 해시의 유효성을 증명하지 않는다.
-- salt/key 인코딩·길이 등의 엄격한 검사는 Java PasswordMigration --check가 수행한다.
SELECT
    COUNT(*) AS total_users,
    COALESCE(SUM(CASE
        WHEN CAST(LEFT(password, CHAR_LENGTH('pbkdf2_sha256$600000$')) AS BINARY)
             = CAST('pbkdf2_sha256$600000$' AS BINARY)
         AND CHAR_LENGTH(password) = 90 THEN 1
        ELSE 0 END), 0) AS matching_hash_shape_rows
FROM agency_db.users;

-- 4. 역할 값과 분포 확인. 기존 PARTNER/ADMIN을 임의로 다른 값으로 바꾸지 않는다.
SELECT role, COUNT(*) AS user_rows
FROM agency_db.users GROUP BY role ORDER BY role;

-- 5. 로그인 검증에 사용할 실제 협력업체 애플리케이션 계정을 사용자가 선택한다.
-- WasToDb는 JDBC용 MySQL 계정이므로 이 웹 로그인 계정과 다르다.
SELECT user_id, username, role
FROM agency_db.users
WHERE role = 'PARTNER'
ORDER BY user_id LIMIT 5;
