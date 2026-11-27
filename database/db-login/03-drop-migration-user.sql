-- 2026-11-23 / 실제 Tomcat의 DB 기반 로그인 검증이 끝난 뒤 DB root에서 실행한다.
-- 실행 전에 PasswordMigration CLI 프로세스가 종료됐는지 확인한다.
-- 앱용 WasToDb 계정 및 백업 테이블은 이 스크립트가 삭제하지 않는다.

DROP USER 'diaglab_migrate'@'10.0.31.203';

SELECT COUNT(*) AS remaining_migration_accounts
FROM mysql.user
WHERE User = 'diaglab_migrate' AND Host = '10.0.31.203';

-- 예상 remaining_migration_accounts=0.
-- 평문 비밀번호 백업은 별도 보존 기한과 정리 여부를 결정해 수동으로 처리한다.
