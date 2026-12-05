-- =============================================================================
-- database/seed.sql — 최소 시드(신규 환경 자립 동작용). 전체 데이터는 load-db.sh + 덤프.
-- 주의: 아래 비밀번호 해시는 "의도적 취약 훈련 랩"의 테스트 계정 전용이다.
--       3개 계정 모두 로그인 비밀번호 = 'Xxe-Lab-2026!' (PBKDF2-SHA256). 운영 사용 금지.
--       → verify-tiers.sh e2e 를 쓰려면 .env 의 LAB_TEST_PASSWORD=Xxe-Lab-2026! 로 맞춘다.
-- FK 순서: users → projects (→ documents 는 업로드로 생성).
-- 멱등: INSERT IGNORE (이미 있으면 건너뜀). load-db.sh 로 전체 덤프 적재 시 덮어써진다.
-- =============================================================================
INSERT IGNORE INTO users (user_id, username, password, full_name, role, email) VALUES
 (1,  'admin_kim', 'pbkdf2_sha256$600000$FoGH8OelUGi4dLpQe5JIxQ==$kn2SUAe4nMaFDzDHYvDNp+p0n2/opdX40beXoWlW/y4=', '관리자1', 'ADMIN',   'admin1@lab.local'),
 (2,  'admin_lee', 'pbkdf2_sha256$600000$FoGH8OelUGi4dLpQe5JIxQ==$kn2SUAe4nMaFDzDHYvDNp+p0n2/opdX40beXoWlW/y4=', '관리자2', 'ADMIN',   'admin2@lab.local'),
 (86, 'labtester', 'pbkdf2_sha256$600000$FoGH8OelUGi4dLpQe5JIxQ==$kn2SUAe4nMaFDzDHYvDNp+p0n2/opdX40beXoWlW/y4=', 'Lab Tester', 'PARTNER', 'labtester@lab.local');

INSERT IGNORE INTO projects (project_id, project_code, project_name, budget, user_id) VALUES
 (1, 'PRJ-2026-001', '차세대 공공 클라우드 통합 인프라 구축',        1000000000, 2),
 (2, 'PRJ-2026-002', '국가 주요 기반시설 사이버 위협 탐지 고도화',   500000000, 1),
 (3, 'PRJ-2026-003', '지능형 교통 제어 시스템(ITS) 데이터 허브 개발', 800000000, 2);
