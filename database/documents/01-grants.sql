-- 2026-11-24 / DB 인스턴스의 MySQL root에서 실행한다.
-- 기존 agency_db.projects/documents/users 테이블은 재생성하지 않는다.
-- 기존 앱 계정 WasToDb와 users SELECT 권한, REQUIRE SSL 설정은 유지한다.

-- 현재 상태를 먼저 기록한다. 비밀번호/인증 해시는 출력하지 않는다.
SHOW GRANTS FOR 'WasToDb'@'10.0.31.203';

-- 업로드 대상 사업 존재 확인 및 사업 선택 정보 조회.
GRANT SELECT ON agency_db.projects TO 'WasToDb'@'10.0.31.203';

-- 문서 제출 이력 저장과 후속 본인 문서 조회에 필요한 권한만 추가한다.
-- UPDATE, DELETE, 전역 권한이나 GRANT OPTION은 추가하지 않는다.
GRANT SELECT, INSERT ON agency_db.documents TO 'WasToDb'@'10.0.31.203';

SHOW GRANTS FOR 'WasToDb'@'10.0.31.203';

-- HTML/CLI 업로드에서 사용할 실제 사업 ID를 확인한다. 비밀번호는 조회하지 않는다.
SELECT project_id, project_code, project_name
FROM agency_db.projects
ORDER BY project_id LIMIT 20;

-- 조회 결과가 비어 있으면 임의 ID를 고정해 업로드하지 않는다.
-- 팀에서 준비한 실습 사업 데이터가 있는지 먼저 확인한다.
