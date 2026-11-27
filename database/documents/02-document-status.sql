-- 2026-11-24: 본인 문서 목록에서 표시할 상태 컬럼 추가
-- DB 인스턴스의 MySQL 관리자 세션에서 단계별로 실행한다.
-- 전체 파일을 한 번에 SOURCE하지 말고 1단계 결과를 먼저 확인한다.
-- 기존 테이블/문서/외래키/사용자 계정은 재생성하지 않는다.

-- 1. 먼저 실행: 결과가 0행일 때만 2단계를 실행한다.
SHOW COLUMNS FROM agency_db.documents LIKE 'status';

-- 이미 컬럼이 있으면 ALTER를 실행하지 않고 현재 정의를 확인한다.
-- 다른 정의나 기존 상태 값을 임의로 덮어쓰지 않는다.

-- 2. status가 없을 때 한 번만 실행한다.
-- 기존 더미 문서도 기본값 SUBMITTED로 초기화된다.
-- 이는 실제 처리 이력을 복원하거나 미리보기 성공을 뜻하지 않는다.
ALTER TABLE agency_db.documents
    ADD COLUMN status VARCHAR(20) NOT NULL DEFAULT 'SUBMITTED'
    COMMENT '문서 처리 상태';

-- 3. 정의와 상태별 건수 확인. 비밀번호/파일 내용은 조회하지 않는다.
SHOW COLUMNS FROM agency_db.documents LIKE 'status';

SELECT status, COUNT(*) AS document_count
FROM agency_db.documents
GROUP BY status
ORDER BY status;

-- 목록 기능은 기존 WasToDb의 documents/projects SELECT를 사용한다.
-- 이 변경으로 앱에 UPDATE/DELETE/ALTER 권한을 추가하지 않는다.
