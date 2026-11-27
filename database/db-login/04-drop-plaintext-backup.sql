-- 2026-11-23 / DB root에서 문장을 하나씩 실행한다.
-- 적용 조건: 최종 --check가 total=85, plaintext=0, hashed=85이며,
-- WAS 및 Web 경유 실제 로그인/세션/로그아웃 검증이 모두 완료된 상태.
-- SELECT 결과를 확인한 뒤 다음 문장을 수동으로 실행한다.

SELECT
    (SELECT COUNT(*) FROM agency_db.users) AS current_users,
    (SELECT COUNT(*) FROM diaglab_auth_backup.users_password_20261123) AS backup_users,
    (SELECT COUNT(*)
     FROM diaglab_auth_backup.users_password_20261123 AS b
     LEFT JOIN agency_db.users AS u ON u.user_id = b.user_id
     WHERE u.user_id IS NULL) AS missing_original_ids;

-- current_users=85, backup_users=85, missing_original_ids=0인 경우에 진행한다.
-- 삭제 이후 계정 비밀번호는 필요 시 재설정하여 관리한다.
DROP TABLE diaglab_auth_backup.users_password_20261123;

SELECT COUNT(*) AS remaining_plaintext_backup_tables
FROM information_schema.tables
WHERE table_schema = 'diaglab_auth_backup'
  AND table_name = 'users_password_20261123';

SELECT COUNT(*) AS current_users FROM agency_db.users;

-- 예상: remaining_plaintext_backup_tables=0, current_users=85.
